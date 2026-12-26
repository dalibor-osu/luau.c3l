#include "Luau/Common.h"
#include "Luau/ExperimentalFlags.h"
#include "Luau/FileUtils.h"
#include "Luau/Require.h"
#include "Luau/VfsNavigator.h"

#include "lua.h"
#include "luacode.h"
#include "lualib.h"

#include <mutex>
#include <new>
#include <optional>
#include <string>
#include <string_view>

#include <stddef.h>
#include <stdlib.h>
#include <string.h>

LUAU_FASTFLAG(LuauCyclicRequireShortCircuit)

struct LoadData
{
    const char* chunkname;
    char* bytecode;
    size_t size;
    int status;
};

static int loadProtected(lua_State* L)
{
    LoadData* data = static_cast<LoadData*>(lua_tolightuserdata(L, 1));
    if (!data->bytecode)
    {
        data->status = LUA_ERRMEM;
        lua_pushstring(L, "not enough memory");
        return 1;
    }

    data->status = luau_load(L, data->chunkname, data->bytecode, data->size, 0) == LUA_OK ? LUA_OK : LUA_ERRSYNTAX;
    return 1;
}

static void prepareLoad(lua_State* L, LoadData* data)
{
    lua_pushcfunction(L, loadProtected, "load");
    lua_pushlightuserdata(L, data);
}

static int finishLoad(lua_State* L, LoadData* data, const char* source, size_t size, const char* chunkname)
{
    lua_CompileOptions options = {};
    options.optimizationLevel = 1;
    options.debugLevel = 1;
    options.typeInfoLevel = 1;

    data->chunkname = chunkname;
    data->bytecode = luau_compile(source, size, &options, &data->size);
    int status = lua_pcall(L, 1, 1, 0);
    free(data->bytecode);
    data->bytecode = nullptr;
    return status == LUA_OK ? data->status : LUA_ERRMEM;
}

static int loadSource(lua_State* L, const char* source, size_t size, const char* chunkname)
{
    LoadData data = {};
    prepareLoad(L, &data);
    return finishLoad(L, &data, source, size, chunkname);
}

static luarequire_NavigateResult convert(NavigationStatus status)
{
    if (status == NavigationStatus::Success)
        return NAVIGATE_SUCCESS;
    else if (status == NavigationStatus::Ambiguous)
        return NAVIGATE_AMBIGUOUS;
    else
        return NAVIGATE_NOT_FOUND;
}

static luarequire_WriteResult write(const std::optional<std::string>& contents, char* buffer, size_t bufferSize, size_t* sizeOut)
{
    if (!contents)
        return WRITE_FAILURE;

    *sizeOut = contents->size() + 1;
    if (bufferSize < *sizeOut)
        return WRITE_BUFFER_TOO_SMALL;

    memcpy(buffer, contents->c_str(), *sizeOut);
    return WRITE_SUCCESS;
}

static VfsNavigator& navigator(void* ctx)
{
    return *static_cast<VfsNavigator*>(ctx);
}

static bool isRequireAllowed(lua_State* L, void* ctx, const char* requirerChunkname)
{
    std::string_view chunkname = requirerChunkname;
    return chunkname == "=stdin" || (!chunkname.empty() && chunkname[0] == '@');
}

static luarequire_NavigateResult reset(lua_State* L, void* ctx, const char* requirerChunkname)
{
    std::string chunkname = requirerChunkname;
    if (chunkname == "=stdin")
        return convert(navigator(ctx).resetToStdIn());
    else if (!chunkname.empty() && chunkname[0] == '@')
        return convert(navigator(ctx).resetToPath(chunkname.substr(1)));

    return NAVIGATE_NOT_FOUND;
}

static luarequire_NavigateResult jumpToAlias(lua_State* L, void* ctx, const char* path)
{
    if (!isAbsolutePath(path))
        return NAVIGATE_NOT_FOUND;

    return convert(navigator(ctx).resetToPath(path));
}

static luarequire_NavigateResult toParent(lua_State* L, void* ctx)
{
    return convert(navigator(ctx).toParent());
}

static luarequire_NavigateResult toChild(lua_State* L, void* ctx, const char* name)
{
    return convert(navigator(ctx).toChild(name));
}

static bool isModulePresent(lua_State* L, void* ctx)
{
    return isFile(navigator(ctx).getFilePath());
}

static luarequire_WriteResult getChunkname(lua_State* L, void* ctx, char* buffer, size_t bufferSize, size_t* sizeOut)
{
    return write("@" + navigator(ctx).getFilePath(), buffer, bufferSize, sizeOut);
}

static luarequire_WriteResult getAbsolutePath(lua_State* L, void* ctx, char* buffer, size_t bufferSize, size_t* sizeOut)
{
    return write(navigator(ctx).getAbsoluteFilePath(), buffer, bufferSize, sizeOut);
}

static luarequire_ConfigStatus getConfigStatus(lua_State* L, void* ctx)
{
    switch (navigator(ctx).getConfigStatus())
    {
    case VfsNavigator::ConfigStatus::Ambiguous:
        return CONFIG_AMBIGUOUS;
    case VfsNavigator::ConfigStatus::PresentJson:
        return CONFIG_PRESENT_JSON;
    case VfsNavigator::ConfigStatus::PresentLuau:
        return CONFIG_PRESENT_LUAU;
    default:
        return CONFIG_ABSENT;
    }
}

static luarequire_WriteResult getConfig(lua_State* L, void* ctx, char* buffer, size_t bufferSize, size_t* sizeOut)
{
    return write(navigator(ctx).getConfig(), buffer, bufferSize, sizeOut);
}

static int loadModule(lua_State* L, void* ctx, const char* path, const char* chunkname, const char* loadname)
{
    lua_State* GL = lua_mainthread(L);
    lua_State* ML = lua_newthread(GL);
    lua_xmove(GL, L, 1);
    luaL_sandboxthread(ML);

    bool hadContents = false;
    int status = LUA_OK;
    LoadData data = {};
    prepareLoad(ML, &data);

    {
        std::optional<std::string> contents = readFile(loadname);
        hadContents = contents.has_value();

        if (contents)
            status = finishLoad(ML, &data, contents->data(), contents->size(), chunkname);
    }

    if (!hadContents)
        luaL_error(L, "could not read file '%s'", loadname);

    if (status == LUA_OK)
    {
        if (FFlag::LuauCyclicRequireShortCircuit && lua_usesexport(ML, -1) != 0)
            luarequire_createplaceholder(L);

        status = lua_resume(ML, L, 0);

        if (status == LUA_OK)
        {
            if (lua_gettop(ML) != 1)
                luaL_error(L, "module must return a single value");
        }
        else if (status == LUA_YIELD)
            luaL_error(L, "module can not yield");
        else if (!lua_isstring(ML, -1))
            luaL_error(L, "unknown error while running module");
        else
            luaL_error(L, "error while running module: %s", lua_tostring(ML, -1));
    }

    lua_xmove(ML, L, 1);
    lua_remove(L, -2);
    return 1;
}

static void initRequire(luarequire_Configuration* config)
{
    config->is_require_allowed = isRequireAllowed;
    config->reset = reset;
    config->jump_to_alias = jumpToAlias;
    config->to_parent = toParent;
    config->to_child = toChild;
    config->is_module_present = isModulePresent;
    config->get_config_status = getConfigStatus;
    config->get_chunkname = getChunkname;
    config->get_loadname = getAbsolutePath;
    config->get_cache_key = getAbsolutePath;
    config->get_config = getConfig;
    config->load = loadModule;
}

static int loadString(lua_State* L)
{
    size_t size = 0;
    const char* source = luaL_checklstring(L, 1, &size);
    const char* chunkname = luaL_optstring(L, 2, source);

    lua_setsafeenv(L, LUA_GLOBALSINDEX, false);

    if (loadSource(L, source, size, chunkname) == LUA_OK)
        return 1;

    lua_pushnil(L);
    lua_insert(L, -2);
    return 2;
}

static int collectGarbage(lua_State* L)
{
    const char* option = luaL_optstring(L, 1, "collect");

    if (strcmp(option, "collect") == 0)
    {
        lua_gc(L, LUA_GCCOLLECT, 0);
        return 0;
    }

    if (strcmp(option, "count") == 0)
    {
        lua_pushnumber(L, lua_gc(L, LUA_GCCOUNT, 0));
        return 1;
    }

    luaL_error(L, "collectgarbage must be called with 'count' or 'collect'");
}

extern "C" void luauc3_enable_features()
{
    static std::once_flag once;
    std::call_once(
        once,
        []
        {
            for (Luau::FValue<bool>* flag = Luau::FValue<bool>::list; flag; flag = flag->next)
                if (strncmp(flag->name, "Luau", 4) == 0 && !Luau::isAnalysisFlagExperimental(flag->name))
                    flag->value = true;
        }
    );
}

extern "C" void luauc3_open_tool_globals(lua_State* L)
{
    lua_pushcfunction(L, loadString, "loadstring");
    lua_setglobal(L, "loadstring");
    lua_pushcfunction(L, collectGarbage, "collectgarbage");
    lua_setglobal(L, "collectgarbage");

    void* ctx = lua_newuserdatadtor(
        L,
        sizeof(VfsNavigator),
        [](lua_State*, void* ptr)
        {
            static_cast<VfsNavigator*>(ptr)->~VfsNavigator();
        }
    );
    new (ctx) VfsNavigator();
    lua_rawsetp(L, LUA_REGISTRYINDEX, ctx);

    luaopen_require(L, initRequire, ctx);
}

extern "C" int luauc3_load_string(lua_State* L, const char* source, size_t size, const char* chunkname)
{
    return loadSource(L, source, size, chunkname);
}

extern "C" int luauc3_load_file(lua_State* L, const char* name)
{
    int status = -1;
    LoadData data = {};
    prepareLoad(L, &data);

    {
        std::string path = name;
        if (!isFile(path))
        {
            if (isFile(path + ".luau"))
                path += ".luau";
            else if (isFile(path + ".lua"))
                path += ".lua";
        }

        std::optional<std::string> source = readFile(path);
        if (source)
        {
            std::string chunkname = "@" + normalizePath(name);
            status = finishLoad(L, &data, source->data(), source->size(), chunkname.c_str());
        }
    }

    if (status == -1)
    {
        lua_pop(L, 2);
        lua_pushfstring(L, "could not read file '%s'", name);
    }

    return status;
}

extern "C" const size_t luauc3_layout[] = {
    sizeof(lua_Debug),
    offsetof(lua_Debug, name),
    offsetof(lua_Debug, what),
    offsetof(lua_Debug, source),
    offsetof(lua_Debug, short_src),
    offsetof(lua_Debug, linedefined),
    offsetof(lua_Debug, currentline),
    offsetof(lua_Debug, protoid),
    offsetof(lua_Debug, bytecodeid),
    offsetof(lua_Debug, nupvals),
    offsetof(lua_Debug, nparams),
    offsetof(lua_Debug, isvararg),
    offsetof(lua_Debug, userdata),
    offsetof(lua_Debug, ssbuf),
    sizeof(lua_Callbacks),
    offsetof(lua_Callbacks, userdata),
    offsetof(lua_Callbacks, interrupt),
    offsetof(lua_Callbacks, panic),
    offsetof(lua_Callbacks, userthread),
    offsetof(lua_Callbacks, useratom),
    offsetof(lua_Callbacks, userfinalizer),
    offsetof(lua_Callbacks, debugbreak),
    offsetof(lua_Callbacks, debugstep),
    offsetof(lua_Callbacks, debuginterrupt),
    offsetof(lua_Callbacks, debugprotectederror),
    offsetof(lua_Callbacks, onallocate),
    offsetof(lua_Callbacks, preresume),
    offsetof(lua_Callbacks, postresume),
    offsetof(lua_Callbacks, onfree),
    sizeof(lua_CompileOptions),
    offsetof(lua_CompileOptions, optimizationLevel),
    offsetof(lua_CompileOptions, debugLevel),
    offsetof(lua_CompileOptions, typeInfoLevel),
    offsetof(lua_CompileOptions, coverageLevel),
    offsetof(lua_CompileOptions, vectorLib),
    offsetof(lua_CompileOptions, vectorCtor),
    offsetof(lua_CompileOptions, vectorType),
    offsetof(lua_CompileOptions, vectorPrecision),
    offsetof(lua_CompileOptions, mutableGlobals),
    offsetof(lua_CompileOptions, userdataTypes),
    offsetof(lua_CompileOptions, librariesWithKnownMembers),
    offsetof(lua_CompileOptions, libraryMemberTypeCb),
    offsetof(lua_CompileOptions, libraryMemberConstantCb),
    offsetof(lua_CompileOptions, disabledBuiltins),
    sizeof(luaL_Reg),
    offsetof(luaL_Reg, name),
    offsetof(luaL_Reg, func),
    sizeof(luaL_Strbuf),
    offsetof(luaL_Strbuf, p),
    offsetof(luaL_Strbuf, end),
    offsetof(luaL_Strbuf, L),
    offsetof(luaL_Strbuf, storage),
    offsetof(luaL_Strbuf, buffer),
    sizeof(luarequire_Configuration),
    offsetof(luarequire_Configuration, is_require_allowed),
    offsetof(luarequire_Configuration, reset),
    offsetof(luarequire_Configuration, jump_to_alias),
    offsetof(luarequire_Configuration, to_alias_override),
    offsetof(luarequire_Configuration, to_alias_fallback),
    offsetof(luarequire_Configuration, to_parent),
    offsetof(luarequire_Configuration, to_child),
    offsetof(luarequire_Configuration, is_module_present),
    offsetof(luarequire_Configuration, get_chunkname),
    offsetof(luarequire_Configuration, get_loadname),
    offsetof(luarequire_Configuration, get_cache_key),
    offsetof(luarequire_Configuration, get_config_status),
    offsetof(luarequire_Configuration, get_alias),
    offsetof(luarequire_Configuration, get_config),
    offsetof(luarequire_Configuration, get_luau_config_timeout),
    offsetof(luarequire_Configuration, load),
};

extern "C" const int luauc3_constants[] = {
    LUA_REGISTRYINDEX, LUA_ENVIRONINDEX, LUA_GLOBALSINDEX, LUA_MULTRET, LUA_NOREF, LUA_REFNIL, LUA_MINSTACK, LUA_UTAG_LIMIT,
    LUA_LUTAG_LIMIT, LUA_MEMORY_CATEGORIES, LUA_VECTOR_SIZE, LUA_IDSIZE, LUA_BUFFERSIZE,
    LUA_OK, LUA_YIELD, LUA_ERRRUN, LUA_ERRSYNTAX, LUA_ERRMEM, LUA_ERRERR, LUA_BREAK,
    LUA_CORUN, LUA_COSUS, LUA_CONOR, LUA_COFIN, LUA_COERR,
    LUA_TNONE, LUA_TNIL, LUA_TBOOLEAN, LUA_TLIGHTUSERDATA, LUA_TNUMBER, LUA_TVECTOR, LUA_TSTRING, LUA_TTABLE, LUA_TFUNCTION, LUA_TUSERDATA,
    LUA_TTHREAD, LUA_TBUFFER, LUA_TCLASS, LUA_TOBJECT,
    LUA_GCSTOP, LUA_GCRESTART, LUA_GCCOLLECT, LUA_GCCOUNT, LUA_GCCOUNTB, LUA_GCISRUNNING, LUA_GCSTEP, LUA_GCSETGOAL, LUA_GCSETSTEPMUL,
    LUA_GCSETSTEPSIZE, LUA_GCISPAUSED,
    NAVIGATE_SUCCESS, NAVIGATE_AMBIGUOUS, NAVIGATE_NOT_FOUND, WRITE_SUCCESS, WRITE_BUFFER_TOO_SMALL, WRITE_FAILURE,
    CONFIG_ABSENT, CONFIG_AMBIGUOUS, CONFIG_PRESENT_JSON, CONFIG_PRESENT_LUAU,
};
