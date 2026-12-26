module luau::raw;

const CInt MULTRET = -1;

const CInt MAXCSTACK = 8000;
const CInt REGISTRYINDEX = -MAXCSTACK - 2000;
const CInt ENVIRONINDEX = -MAXCSTACK - 2001;
const CInt GLOBALSINDEX = -MAXCSTACK - 2002;

const CInt NOREF = -1;
const CInt REFNIL = 0;

const CInt MINSTACK = 20;
const CInt UTAG_LIMIT = 128;
const CInt LUTAG_LIMIT = 128;
const CInt MEMORY_CATEGORIES = 256;
const CInt VECTOR_SIZE = 3;
const usz IDSIZE = 256;

constset Status : inline CInt {
    OK = 0,
    YIELD = 1,
    ERRRUN = 2,
    ERRSYNTAX = 3,
    ERRMEM = 4,
    ERRERR = 5,
    BREAK = 6
}

constset CoStatus : inline CInt {
    CORUN = 0,
    COSUS = 1,
    CONOR = 2,
    COFIN = 3,
    COERR = 4
}

constset Type : inline CInt {
    NONE = -1,
    NIL = 0,
    BOOLEAN = 1,
    LIGHTUSERDATA = 2,
    NUMBER = 3,
    VECTOR = 4,
    STRING = 5,
    TABLE = 6,
    FUNCTION = 7,
    USERDATA = 8,
    THREAD = 9,
    BUFFER = 10,
    CLASS = 11,
    OBJECT = 12
}

constset GCOp : inline CInt {
    GCSTOP = 0,
    GCRESTART = 1,
    GCCOLLECT = 2,
    GCCOUNT = 3,
    GCCOUNTB = 4,
    GCISRUNNING = 5,
    GCSTEP = 6,
    GCSETGOAL = 7,
    GCSETSTEPMUL = 8,
    GCSETSTEPSIZE = 9,
    GCISPAUSED = 10
}

typedef LuaState = void;
alias CompileConstant = void*;

alias CFunction = fn CInt(LuaState* state);
alias Continuation = fn CInt(LuaState* state, CInt status);
alias Alloc = fn void*(void* ud, void* ptr, usz osize, usz nsize);
alias CageAlloc = fn void*(void* ud, void* ptr, usz osize, usz nsize, CInt type);
alias Release = fn void(void* owner);
alias Destructor = fn void(LuaState* state, void* userdata);
alias CategoryName = fn ZString(LuaState* state, char memcat);
alias UserdataMark = fn void(LuaState* state, void* ud);
alias EmbedderMark = fn void(LuaState* state, CInt ref);
alias EmbedderGc = fn CInt(LuaState* state, EmbedderMark markref);
alias UserdataDirectAccess = fn void(LuaState* state, void* data, CInt atom, ushort* cachedslot, CInt utag);
alias UserdataDirectNamecall = fn CInt(LuaState* state, void* data, CInt atom, ushort* cachedslot, CInt utag);
alias UserdataDirectFieldGet = fn void(void* ud, void* result);
alias Hook = fn void(LuaState* state, Debug* ar);
alias Coverage = fn void(void* context, ZString function, CInt linedefined, CInt depth, CInt* hits, usz size);
alias CounterFunction = fn void(void* context, ZString function, CInt linedefined);
alias CounterValue = fn void(void* context, CInt kind, CInt line, ulong hits);
alias LibraryMemberTypeCallback = fn CInt(ZString library, ZString member);
alias LibraryMemberConstantCallback = fn void(ZString library, ZString member, CompileConstant* constant);

struct Debug {
    ZString name;
    ZString what;
    ZString source;
    ZString short_src;
    CInt linedefined;
    CInt currentline;
    CInt protoid;
    CInt bytecodeid;
    char nupvals;
    char nparams;
    char isvararg;
    void* userdata;
    char[IDSIZE] ssbuf;
}

alias InterruptFn = fn void(LuaState* state, CInt gc);
alias PanicFn = fn void(LuaState* state, CInt errcode);
alias UserthreadFn = fn void(LuaState* parent, LuaState* state);
alias UseratomFn = fn short(LuaState* state, char* s, usz l);
alias UserfinalizerFn = fn void(LuaState* state, LuaState* co);
alias DebugbreakFn = fn void(LuaState* state, Debug* ar);
alias DebugstepFn = fn void(LuaState* state, Debug* ar);
alias DebuginterruptFn = fn void(LuaState* state, Debug* ar);
alias DebugprotectederrorFn = fn void(LuaState* state);
alias OnallocateFn = fn void(LuaState* state, void* block, usz osize, usz nsize, char memcat, CInt tt, CInt tag);
alias PreresumeFn = fn void(LuaState* state);
alias PostresumeFn = fn void(LuaState* state);
alias OnfreeFn = fn void(LuaState* state, void* block);

struct Callbacks {
    void* userdata;
    InterruptFn interrupt;
    PanicFn panic;
    UserthreadFn userthread;
    UseratomFn useratom;
    UserfinalizerFn userfinalizer;
    DebugbreakFn debugbreak;
    DebugstepFn debugstep;
    DebuginterruptFn debuginterrupt;
    DebugprotectederrorFn debugprotectederror;
    OnallocateFn onallocate;
    PreresumeFn preresume;
    PostresumeFn postresume;
    OnfreeFn onfree;
}

struct CompileOptions {
    CInt optimizationLevel;
    CInt debugLevel;
    CInt typeInfoLevel;
    CInt coverageLevel;
    ZString vectorLib;
    ZString vectorCtor;
    ZString vectorType;
    CInt vectorPrecision;
    ZString* mutableGlobals;
    ZString* userdataTypes;
    ZString* librariesWithKnownMembers;
    LibraryMemberTypeCallback libraryMemberTypeCb;
    LibraryMemberConstantCallback libraryMemberConstantCb;
    ZString* disabledBuiltins;
}

extern fn LuaState* newstate(Alloc allocator, void* ud) @cname("lua_newstate");
extern fn void close(LuaState* state) @cname("lua_close");
extern fn LuaState* newthread(LuaState* state) @cname("lua_newthread");
extern fn LuaState* mainthread(LuaState* state) @cname("lua_mainthread");
extern fn void resetthread(LuaState* state) @cname("lua_resetthread");
extern fn CInt isthreadreset(LuaState* state) @cname("lua_isthreadreset");
extern fn CInt absindex(LuaState* state, CInt idx) @cname("lua_absindex");
extern fn CInt gettop(LuaState* state) @cname("lua_gettop");
extern fn void settop(LuaState* state, CInt idx) @cname("lua_settop");
extern fn void pushvalue(LuaState* state, CInt idx) @cname("lua_pushvalue");
extern fn void remove(LuaState* state, CInt idx) @cname("lua_remove");
extern fn void insert(LuaState* state, CInt idx) @cname("lua_insert");
extern fn void replace(LuaState* state, CInt idx) @cname("lua_replace");
extern fn CInt checkstack(LuaState* state, CInt size) @cname("lua_checkstack");
extern fn void rawcheckstack(LuaState* state, CInt size) @cname("lua_rawcheckstack");
extern fn void xmove(LuaState* from, LuaState* to, CInt n) @cname("lua_xmove");
extern fn void xpush(LuaState* from, LuaState* to, CInt idx) @cname("lua_xpush");
extern fn CInt isnumber(LuaState* state, CInt idx) @cname("lua_isnumber");
extern fn CInt isstring(LuaState* state, CInt idx) @cname("lua_isstring");
extern fn CInt iscfunction(LuaState* state, CInt idx) @cname("lua_iscfunction");
extern fn CInt isLfunction(LuaState* state, CInt idx) @cname("lua_isLfunction");
extern fn CInt isuserdata(LuaState* state, CInt idx) @cname("lua_isuserdata");
extern fn CInt type(LuaState* state, CInt idx) @cname("lua_type");
extern fn ZString typename(LuaState* state, CInt tp) @cname("lua_typename");
extern fn CInt equal(LuaState* state, CInt idx1, CInt idx2) @cname("lua_equal");
extern fn CInt rawequal(LuaState* state, CInt idx1, CInt idx2) @cname("lua_rawequal");
extern fn CInt lessthan(LuaState* state, CInt idx1, CInt idx2) @cname("lua_lessthan");
extern fn double tonumberx(LuaState* state, CInt idx, CInt* isnum) @cname("lua_tonumberx");
extern fn CInt tointegerx(LuaState* state, CInt idx, CInt* isnum) @cname("lua_tointegerx");
extern fn CUInt tounsignedx(LuaState* state, CInt idx, CInt* isnum) @cname("lua_tounsignedx");
extern fn float* tovector(LuaState* state, CInt idx) @cname("lua_tovector");
extern fn CInt toboolean(LuaState* state, CInt idx) @cname("lua_toboolean");
extern fn ZString tolstring(LuaState* state, CInt idx, usz* len) @cname("lua_tolstring");
extern fn ZString tostringatom(LuaState* state, CInt idx, CInt* atom) @cname("lua_tostringatom");
extern fn ZString tolstringatom(LuaState* state, CInt idx, usz* len, CInt* atom) @cname("lua_tolstringatom");
extern fn ZString namecallatom(LuaState* state, CInt* atom) @cname("lua_namecallatom");
extern fn CInt objlen(LuaState* state, CInt idx) @cname("lua_objlen");
extern fn CFunction tocfunction(LuaState* state, CInt idx) @cname("lua_tocfunction");
extern fn void* tolightuserdata(LuaState* state, CInt idx) @cname("lua_tolightuserdata");
extern fn void* tolightuserdatatagged(LuaState* state, CInt idx, CInt tag) @cname("lua_tolightuserdatatagged");
extern fn void* touserdata(LuaState* state, CInt idx) @cname("lua_touserdata");
extern fn void* touserdatatagged(LuaState* state, CInt idx, CInt tag) @cname("lua_touserdatatagged");
extern fn CInt userdatatag(LuaState* state, CInt idx) @cname("lua_userdatatag");
extern fn CInt lightuserdatatag(LuaState* state, CInt idx) @cname("lua_lightuserdatatag");
extern fn LuaState* tothread(LuaState* state, CInt idx) @cname("lua_tothread");
extern fn void* tobuffer(LuaState* state, CInt idx, usz* len) @cname("lua_tobuffer");
extern fn void* topointer(LuaState* state, CInt idx) @cname("lua_topointer");
extern fn void pushnil(LuaState* state) @cname("lua_pushnil");
extern fn void pushnumber(LuaState* state, double n) @cname("lua_pushnumber");
extern fn void pushinteger(LuaState* state, CInt n) @cname("lua_pushinteger");
extern fn void pushunsigned(LuaState* state, CUInt n) @cname("lua_pushunsigned");
extern fn void pushvector(LuaState* state, float x, float y, float z) @cname("lua_pushvector");
extern fn void pushlstring(LuaState* state, char* s, usz l) @cname("lua_pushlstring");
extern fn void pushstring(LuaState* state, ZString s) @cname("lua_pushstring");
extern fn ZString pushfstringL(LuaState* state, ZString fmt, ...) @cname("lua_pushfstringL");
extern fn void pushcclosurek(LuaState* state, CFunction func, ZString debugname, CInt nup, Continuation cont) @cname("lua_pushcclosurek");
extern fn void pushboolean(LuaState* state, CInt b) @cname("lua_pushboolean");
extern fn CInt pushthread(LuaState* state) @cname("lua_pushthread");
extern fn void pushlightuserdatatagged(LuaState* state, void* p, CInt tag) @cname("lua_pushlightuserdatatagged");
extern fn void* newuserdatatagged(LuaState* state, usz size, CInt tag) @cname("lua_newuserdatatagged");
extern fn void* newuserdatataggedwithmetatable(LuaState* state, usz size, CInt tag) @cname("lua_newuserdatataggedwithmetatable");
extern fn void* newuserdatadtor(LuaState* state, usz size, Destructor dtor) @cname("lua_newuserdatadtor");
extern fn void* newbuffer(LuaState* state, usz size) @cname("lua_newbuffer");
extern fn CInt gettable(LuaState* state, CInt idx) @cname("lua_gettable");
extern fn CInt getfield(LuaState* state, CInt idx, ZString k) @cname("lua_getfield");
extern fn CInt rawgetfield(LuaState* state, CInt idx, ZString k) @cname("lua_rawgetfield");
extern fn CInt rawget(LuaState* state, CInt idx) @cname("lua_rawget");
extern fn CInt rawgeti(LuaState* state, CInt idx, CInt n) @cname("lua_rawgeti");
extern fn CInt rawgetptagged(LuaState* state, CInt idx, void* p, CInt tag) @cname("lua_rawgetptagged");
extern fn void createtable(LuaState* state, CInt narr, CInt nrec) @cname("lua_createtable");
extern fn void setreadonly(LuaState* state, CInt idx, CInt enabled) @cname("lua_setreadonly");
extern fn CInt getreadonly(LuaState* state, CInt idx) @cname("lua_getreadonly");
extern fn void setsafeenv(LuaState* state, CInt idx, CInt enabled) @cname("lua_setsafeenv");
extern fn CInt getmetatable(LuaState* state, CInt objindex) @cname("lua_getmetatable");
extern fn void getfenv(LuaState* state, CInt idx) @cname("lua_getfenv");
extern fn void settable(LuaState* state, CInt idx) @cname("lua_settable");
extern fn void setfield(LuaState* state, CInt idx, ZString k) @cname("lua_setfield");
extern fn void rawsetfield(LuaState* state, CInt idx, ZString k) @cname("lua_rawsetfield");
extern fn void rawset(LuaState* state, CInt idx) @cname("lua_rawset");
extern fn void rawseti(LuaState* state, CInt idx, CInt n) @cname("lua_rawseti");
extern fn void rawsetptagged(LuaState* state, CInt idx, void* p, CInt tag) @cname("lua_rawsetptagged");
extern fn CInt setmetatable(LuaState* state, CInt objindex) @cname("lua_setmetatable");
extern fn CInt setfenv(LuaState* state, CInt idx) @cname("lua_setfenv");
extern fn CInt load(LuaState* state, ZString chunkname, char* data, usz size, CInt env) @cname("luau_load");
extern fn CInt loadlazy(LuaState* state, ZString chunkname, char* data, usz size, CInt env, void* owner, Release release) @cname("luau_loadlazy");
extern fn void call(LuaState* state, CInt nargs, CInt nresults) @cname("lua_call");
extern fn CInt pcall(LuaState* state, CInt nargs, CInt nresults, CInt errfunc) @cname("lua_pcall");
extern fn CInt cpcall(LuaState* state, CFunction func, void* ud) @cname("lua_cpcall");
extern fn CInt callyieldable(LuaState* state, CInt nargs, CInt nresults) @cname("lua_callyieldable");
extern fn CInt pcallyieldable(LuaState* state, CInt nargs, CInt nresults, CInt errfunc) @cname("lua_pcallyieldable");
extern fn CInt yield(LuaState* state, CInt nresults) @cname("lua_yield");
extern fn CInt breakthread(LuaState* state) @cname("lua_break");
extern fn CInt resume(LuaState* state, LuaState* from, CInt narg) @cname("lua_resume");
extern fn CInt resumeerror(LuaState* state, LuaState* from) @cname("lua_resumeerror");
extern fn CInt status(LuaState* state) @cname("lua_status");
extern fn CInt isyieldable(LuaState* state) @cname("lua_isyieldable");
extern fn void* getthreaddata(LuaState* state) @cname("lua_getthreaddata");
extern fn void setthreaddata(LuaState* state, void* data) @cname("lua_setthreaddata");
extern fn CInt costatus(LuaState* state, LuaState* co) @cname("lua_costatus");
extern fn CInt hasfinalizers(LuaState* state) @cname("lua_hasfinalizers");
extern fn void pushfinalizerfunction(LuaState* state, LuaState* co, CInt toclose) @cname("lua_pushfinalizerfunction");
extern fn void addfinalizer(LuaState* state, LuaState* co, CInt idx) @cname("lua_addfinalizer");
extern fn CInt gc(LuaState* state, CInt what, CInt data) @cname("lua_gc");
extern fn void memorydump(LuaState* state, void* file, CategoryName categoryName) @cname("lua_memorydump");
extern fn void setmemcat(LuaState* state, CInt category) @cname("lua_setmemcat");
extern fn usz totalbytes(LuaState* state, CInt category) @cname("lua_totalbytes");
extern fn long allocationrate(LuaState* state) @cname("lua_allocationrate");
extern fn void error(LuaState* state) @noreturn @cname("lua_error");
extern fn CInt next(LuaState* state, CInt idx) @cname("lua_next");
extern fn CInt rawiter(LuaState* state, CInt idx, CInt iter) @cname("lua_rawiter");
extern fn void concat(LuaState* state, CInt n) @cname("lua_concat");
extern fn void setpointerencodekey(LuaState* state, ulong a, ulong b, ulong c, ulong d) @cname("lua_setpointerencodekey");
extern fn uptr encodepointer(LuaState* state, uptr p) @cname("lua_encodepointer");
extern fn double clock() @cname("lua_clock");
extern fn void setuserdatatag(LuaState* state, CInt idx, CInt tag) @cname("lua_setuserdatatag");
extern fn void setuserdatadtor(LuaState* state, CInt tag, Destructor dtor) @cname("lua_setuserdatadtor");
extern fn Destructor getuserdatadtor(LuaState* state, CInt tag) @cname("lua_getuserdatadtor");
extern fn void setuserdatamark(LuaState* state, CInt tag, UserdataMark markfn) @cname("lua_setuserdatamark");
extern fn void setembeddergc(LuaState* state, EmbedderGc func) @cname("lua_setembeddergc");
extern fn CInt weakref(LuaState* state, CInt idx) @cname("lua_weakref");
extern fn CInt weakunref(LuaState* state, CInt ref) @cname("lua_weakunref");
extern fn CInt getweakref(LuaState* state, CInt ref) @cname("lua_getweakref");
extern fn void setuserdatametatable(LuaState* state, CInt tag) @cname("lua_setuserdatametatable");
extern fn void getuserdatametatable(LuaState* state, CInt tag) @cname("lua_getuserdatametatable");
extern fn ZString getuserdataname(LuaState* state, CInt tag) @cname("lua_getuserdataname");
extern fn CInt registeruserdatadirectaccess(LuaState* state, CInt tag, UserdataDirectAccess get, UserdataDirectAccess set, UserdataDirectNamecall namecall) @cname("lua_registeruserdatadirectaccess");
extern fn void registeruserdatadirectfieldget(LuaState* state, CInt tag, ZString field, UserdataDirectFieldGet func) @cname("lua_registeruserdatadirectfieldget");
extern fn void userdatadirectfield_setnumber(void* result, double n) @cname("lua_userdatadirectfield_setnumber");
extern fn void userdatadirectfield_setvector(void* result, float x, float y, float z) @cname("lua_userdatadirectfield_setvector");
extern fn void userdatadirectfield_setboolean(void* result, CInt b) @cname("lua_userdatadirectfield_setboolean");
extern fn void userdatadirectfield_setnil(void* result) @cname("lua_userdatadirectfield_setnil");
extern fn void setlightuserdataname(LuaState* state, CInt tag, ZString name) @cname("lua_setlightuserdataname");
extern fn ZString getlightuserdataname(LuaState* state, CInt tag) @cname("lua_getlightuserdataname");
extern fn void clonefunction(LuaState* state, CInt idx) @cname("lua_clonefunction");
extern fn CInt usesexport(LuaState* state, CInt idx) @cname("lua_usesexport");
extern fn void cleartable(LuaState* state, CInt idx) @cname("lua_cleartable");
extern fn void clonetable(LuaState* state, CInt idx) @cname("lua_clonetable");
extern fn Alloc getallocf(LuaState* state, void** ud) @cname("lua_getallocf");
extern fn CInt ref(LuaState* state, CInt idx) @cname("lua_ref");
extern fn CInt unref(LuaState* state, CInt ref) @cname("lua_unref");
extern fn void callhook(LuaState* state, Hook hook, void* userdata) @cname("lua_callhook");
extern fn CInt stackdepth(LuaState* state) @cname("lua_stackdepth");
extern fn CInt getinfo(LuaState* state, CInt level, ZString what, Debug* ar) @cname("lua_getinfo");
extern fn CInt getargument(LuaState* state, CInt level, CInt n) @cname("lua_getargument");
extern fn ZString getlocal(LuaState* state, CInt level, CInt n) @cname("lua_getlocal");
extern fn ZString setlocal(LuaState* state, CInt level, CInt n) @cname("lua_setlocal");
extern fn ZString getupvalue(LuaState* state, CInt funcindex, CInt n) @cname("lua_getupvalue");
extern fn ZString setupvalue(LuaState* state, CInt funcindex, CInt n) @cname("lua_setupvalue");
extern fn CInt hascustomexecution(LuaState* state, CInt level) @cname("lua_hascustomexecution");
extern fn CInt incustomexecution(LuaState* state, CInt level) @cname("lua_incustomexecution");
extern fn void singlestep(LuaState* state, CInt enabled) @cname("lua_singlestep");
extern fn CInt breakpoint(LuaState* state, CInt funcindex, CInt line, CInt enabled) @cname("lua_breakpoint");
extern fn CInt atbreakpoint(LuaState* state) @cname("lua_atbreakpoint");
extern fn ZString debugtrace(LuaState* state) @cname("lua_debugtrace");
extern fn void getcoverage(LuaState* state, CInt funcindex, void* context, Coverage callback) @cname("lua_getcoverage");
extern fn void getcounters(LuaState* state, CInt funcindex, void* context, CounterFunction functionvisit, CounterValue countervisit) @cname("lua_getcounters");
extern fn Callbacks* callbacks(LuaState* state) @cname("lua_callbacks");
extern fn void setmemorycage(LuaState* state, CageAlloc alloc, void* ud) @cname("lua_setmemorycage");
extern fn char* compile(char* source, usz size, CompileOptions* options, usz* outsize) @cname("luau_compile");
extern fn void set_compile_constant_nil(CompileConstant* constant) @cname("luau_set_compile_constant_nil");
extern fn void set_compile_constant_boolean(CompileConstant* constant, CInt b) @cname("luau_set_compile_constant_boolean");
extern fn void set_compile_constant_number(CompileConstant* constant, double n) @cname("luau_set_compile_constant_number");
extern fn void set_compile_constant_vector(CompileConstant* constant, float x, float y, float z, float w) @cname("luau_set_compile_constant_vector");
extern fn void set_compile_constant_vectord(CompileConstant* constant, double x, double y, double z, double w) @cname("luau_set_compile_constant_vectord");
extern fn void set_compile_constant_string(CompileConstant* constant, char* s, usz l) @cname("luau_set_compile_constant_string");

extern fn void enableFeatures() @cname("luauc3_enable_features");
extern fn void openToolGlobals(LuaState* state) @cname("luauc3_open_tool_globals");
extern fn CInt loadString(LuaState* state, char* source, usz size, ZString chunkname) @cname("luauc3_load_string");
extern fn CInt loadFile(LuaState* state, ZString name) @cname("luauc3_load_file");

fn CInt upvalueindex(CInt i) => GLOBALSINDEX - i;
fn bool ispseudo(CInt i) => i <= REGISTRYINDEX;

fn CInt getref(LuaState* state, CInt ref) => rawgeti(state, REGISTRYINDEX, ref);
fn double tonumber(LuaState* state, CInt idx) => tonumberx(state, idx, null);
fn CInt tointeger(LuaState* state, CInt idx) => tointegerx(state, idx, null);
fn CUInt tounsigned(LuaState* state, CInt idx) => tounsignedx(state, idx, null);
fn ZString tostring(LuaState* state, CInt idx) => tolstring(state, idx, null);
fn void pop(LuaState* state, CInt n) => settop(state, -n - 1);
fn void newtable(LuaState* state) => createtable(state, 0, 0);
fn void* newuserdata(LuaState* state, usz size) => newuserdatatagged(state, size, 0);
fn CInt strlen(LuaState* state, CInt idx) => objlen(state, idx);

fn bool isfunction(LuaState* state, CInt idx) => type(state, idx) == Type.FUNCTION;
fn bool istable(LuaState* state, CInt idx) => type(state, idx) == Type.TABLE;
fn bool islightuserdata(LuaState* state, CInt idx) => type(state, idx) == Type.LIGHTUSERDATA;
fn bool isnil(LuaState* state, CInt idx) => type(state, idx) == Type.NIL;
fn bool isboolean(LuaState* state, CInt idx) => type(state, idx) == Type.BOOLEAN;
fn bool isvector(LuaState* state, CInt idx) => type(state, idx) == Type.VECTOR;
fn bool isthread(LuaState* state, CInt idx) => type(state, idx) == Type.THREAD;
fn bool isbuffer(LuaState* state, CInt idx) => type(state, idx) == Type.BUFFER;
fn bool isnone(LuaState* state, CInt idx) => type(state, idx) == Type.NONE;
fn bool isnoneornil(LuaState* state, CInt idx) => type(state, idx) <= Type.NIL;
fn bool isclass(LuaState* state, CInt idx) => type(state, idx) == Type.CLASS;
fn bool isobject(LuaState* state, CInt idx) => type(state, idx) == Type.OBJECT;

fn void pushliteral(LuaState* state, String s) => pushlstring(state, s.ptr, (usz)s.len);
fn void pushcfunction(LuaState* state, CFunction func, ZString debugname) => pushcclosurek(state, func, debugname, 0, null);
fn void pushcclosure(LuaState* state, CFunction func, ZString debugname, CInt nup) => pushcclosurek(state, func, debugname, nup, null);
fn void pushlightuserdata(LuaState* state, void* p) => pushlightuserdatatagged(state, p, 0);
fn CInt rawgetp(LuaState* state, CInt idx, void* p) => rawgetptagged(state, idx, p, 0);
fn void rawsetp(LuaState* state, CInt idx, void* p) => rawsetptagged(state, idx, p, 0);
fn void setglobal(LuaState* state, ZString s) => setfield(state, GLOBALSINDEX, s);
fn CInt getglobal(LuaState* state, ZString s) => getfield(state, GLOBALSINDEX, s);
alias pushfstring = pushfstringL;

module luau::rawlib;

import luau::raw;

const usz BUFFERSIZE = 512;

struct Reg {
    ZString name;
    CFunction func;
}

struct Strbuf {
    char* p;
    char* end;
    LuaState* state;
    void* storage;
    char[BUFFERSIZE] buffer;
}

extern fn void register(LuaState* state, ZString libname, Reg* l) @cname("luaL_register");
extern fn CInt getmetafield(LuaState* state, CInt obj, ZString e) @cname("luaL_getmetafield");
extern fn CInt callmeta(LuaState* state, CInt obj, ZString e) @cname("luaL_callmeta");
extern fn void typeerrorL(LuaState* state, CInt narg, ZString tname) @noreturn @cname("luaL_typeerrorL");
extern fn void argerrorL(LuaState* state, CInt narg, ZString extramsg) @noreturn @cname("luaL_argerrorL");
extern fn ZString checklstring(LuaState* state, CInt numArg, usz* l) @cname("luaL_checklstring");
extern fn ZString optlstring(LuaState* state, CInt numArg, ZString def, usz* l) @cname("luaL_optlstring");
extern fn double checknumber(LuaState* state, CInt numArg) @cname("luaL_checknumber");
extern fn double optnumber(LuaState* state, CInt nArg, double def) @cname("luaL_optnumber");
extern fn CInt checkboolean(LuaState* state, CInt narg) @cname("luaL_checkboolean");
extern fn CInt optboolean(LuaState* state, CInt narg, CInt def) @cname("luaL_optboolean");
extern fn CInt checkinteger(LuaState* state, CInt numArg) @cname("luaL_checkinteger");
extern fn CInt optinteger(LuaState* state, CInt nArg, CInt def) @cname("luaL_optinteger");
extern fn CUInt checkunsigned(LuaState* state, CInt numArg) @cname("luaL_checkunsigned");
extern fn CUInt optunsigned(LuaState* state, CInt numArg, CUInt def) @cname("luaL_optunsigned");
extern fn float* checkvector(LuaState* state, CInt narg) @cname("luaL_checkvector");
extern fn float* optvector(LuaState* state, CInt narg, float* def) @cname("luaL_optvector");
extern fn void checkstack(LuaState* state, CInt size, ZString msg) @cname("luaL_checkstack");
extern fn void checktype(LuaState* state, CInt narg, CInt t) @cname("luaL_checktype");
extern fn void checkany(LuaState* state, CInt narg) @cname("luaL_checkany");
extern fn CInt newmetatable(LuaState* state, ZString tname) @cname("luaL_newmetatable");
extern fn void* checkudata(LuaState* state, CInt ud, ZString tname) @cname("luaL_checkudata");
extern fn void* checkudatatagged(LuaState* state, CInt ud, CInt tag) @cname("luaL_checkudatatagged");
extern fn void* checkbuffer(LuaState* state, CInt narg, usz* len) @cname("luaL_checkbuffer");
extern fn void where(LuaState* state, CInt lvl) @cname("luaL_where");
extern fn void errorL(LuaState* state, ZString fmt, ...) @noreturn @cname("luaL_errorL");
extern fn CInt checkoption(LuaState* state, CInt narg, ZString def, ZString* lst) @cname("luaL_checkoption");
extern fn ZString tolstring(LuaState* state, CInt idx, usz* len) @cname("luaL_tolstring");
extern fn LuaState* newstate() @cname("luaL_newstate");
extern fn ZString findtable(LuaState* state, CInt idx, ZString fname, CInt szhint) @cname("luaL_findtable");
extern fn ZString typename(LuaState* state, CInt idx) @cname("luaL_typename");
extern fn void traceback(LuaState* state, LuaState* from, ZString msg, CInt level) @cname("luaL_traceback");
extern fn void buffinit(LuaState* state, Strbuf* buffer) @cname("luaL_buffinit");
extern fn char* buffinitsize(LuaState* state, Strbuf* buffer, usz size) @cname("luaL_buffinitsize");
extern fn char* prepbuffsize(Strbuf* buffer, usz size) @cname("luaL_prepbuffsize");
extern fn void addlstring(Strbuf* buffer, char* s, usz l) @cname("luaL_addlstring");
extern fn void addvalue(Strbuf* buffer) @cname("luaL_addvalue");
extern fn void addvalueany(Strbuf* buffer, CInt idx) @cname("luaL_addvalueany");
extern fn void pushresult(Strbuf* buffer) @cname("luaL_pushresult");
extern fn void pushresultsize(Strbuf* buffer, usz size) @cname("luaL_pushresultsize");
extern fn CInt openbase(LuaState* state) @cname("luaopen_base");
extern fn CInt opencoroutine(LuaState* state) @cname("luaopen_coroutine");
extern fn CInt opentable(LuaState* state) @cname("luaopen_table");
extern fn CInt openos(LuaState* state) @cname("luaopen_os");
extern fn CInt openstring(LuaState* state) @cname("luaopen_string");
extern fn CInt openbit32(LuaState* state) @cname("luaopen_bit32");
extern fn CInt openbuffer(LuaState* state) @cname("luaopen_buffer");
extern fn CInt openutf8(LuaState* state) @cname("luaopen_utf8");
extern fn CInt openclass(LuaState* state) @cname("luaopen_class");
extern fn CInt openmath(LuaState* state) @cname("luaopen_math");
extern fn CInt opendebug(LuaState* state) @cname("luaopen_debug");
extern fn CInt openvector(LuaState* state) @cname("luaopen_vector");
extern fn void openlibs(LuaState* state) @cname("luaL_openlibs");
extern fn void sandbox(LuaState* state) @cname("luaL_sandbox");
extern fn void sandboxthread(LuaState* state) @cname("luaL_sandboxthread");

alias error = errorL;
alias typeerror = typeerrorL;
alias argerror = argerrorL;

fn ZString checkstring(LuaState* state, CInt numArg) => checklstring(state, numArg, null);
fn ZString optstring(LuaState* state, CInt numArg, ZString def) => optlstring(state, numArg, def, null);
fn CInt getmetatable(LuaState* state, ZString name) => raw::getfield(state, raw::REGISTRYINDEX, name);

fn void argcheck(LuaState* state, bool cond, CInt arg, ZString extramsg) {
    if (!cond) argerrorL(state, arg, extramsg);
}

fn void argexpected(LuaState* state, bool cond, CInt arg, ZString tname) {
    if (!cond) typeerrorL(state, arg, tname);
}

fn void addchar(Strbuf* buffer, char c) {
    if (buffer.p >= buffer.end) prepbuffsize(buffer, 1);
    *buffer.p++ = c;
}

fn void addstring(Strbuf* buffer, ZString s) => addlstring(buffer, (char*)s, (usz)s.len());

module luau::rawrequire;

import luau::raw;

constset NavigateResult : inline CInt {
    SUCCESS = 0,
    AMBIGUOUS = 1,
    NOT_FOUND = 2
}

constset WriteResult : inline CInt {
    SUCCESS = 0,
    BUFFER_TOO_SMALL = 1,
    FAILURE = 2
}

constset ConfigStatus : inline CInt {
    ABSENT = 0,
    AMBIGUOUS = 1,
    PRESENT_JSON = 2,
    PRESENT_LUAU = 3
}

alias WriteFn = fn WriteResult(LuaState* state, void* ctx, char* buffer, usz buffer_size, usz* size_out);

alias IsRequireAllowedFn = fn bool(LuaState* state, void* ctx, ZString requirer_chunkname);
alias ResetFn = fn NavigateResult(LuaState* state, void* ctx, ZString requirer_chunkname);
alias JumpToAliasFn = fn NavigateResult(LuaState* state, void* ctx, ZString path);
alias ToAliasOverrideFn = fn NavigateResult(LuaState* state, void* ctx, ZString alias_unprefixed);
alias ToAliasFallbackFn = fn NavigateResult(LuaState* state, void* ctx, ZString alias_unprefixed);
alias ToParentFn = fn NavigateResult(LuaState* state, void* ctx);
alias ToChildFn = fn NavigateResult(LuaState* state, void* ctx, ZString name);
alias IsModulePresentFn = fn bool(LuaState* state, void* ctx);
alias GetConfigStatusFn = fn ConfigStatus(LuaState* state, void* ctx);
alias GetAliasFn = fn WriteResult(LuaState* state, void* ctx, ZString alias_name, char* buffer, usz buffer_size, usz* size_out);
alias GetLuauConfigTimeoutFn = fn CInt(LuaState* state, void* ctx);
alias LoadFn = fn CInt(LuaState* state, void* ctx, ZString path, ZString chunkname, ZString loadname);

struct Configuration {
    IsRequireAllowedFn is_require_allowed;
    ResetFn reset;
    JumpToAliasFn jump_to_alias;
    ToAliasOverrideFn to_alias_override;
    ToAliasFallbackFn to_alias_fallback;
    ToParentFn to_parent;
    ToChildFn to_child;
    IsModulePresentFn is_module_present;
    WriteFn get_chunkname;
    WriteFn get_loadname;
    WriteFn get_cache_key;
    GetConfigStatusFn get_config_status;
    GetAliasFn get_alias;
    WriteFn get_config;
    GetLuauConfigTimeoutFn get_luau_config_timeout;
    LoadFn load;
}

alias ConfigurationInit = fn void(Configuration* config);

extern fn CInt pushrequire(LuaState* state, ConfigurationInit config_init, void* ctx) @cname("luarequire_pushrequire");
extern fn void openrequire(LuaState* state, ConfigurationInit config_init, void* ctx) @cname("luaopen_require");
extern fn CInt pushproxyrequire(LuaState* state, ConfigurationInit config_init, void* ctx) @cname("luarequire_pushproxyrequire");
extern fn CInt registermodule(LuaState* state) @cname("luarequire_registermodule");
extern fn CInt clearcacheentry(LuaState* state) @cname("luarequire_clearcacheentry");
extern fn CInt clearcache(LuaState* state) @cname("luarequire_clearcache");
extern fn void lockplaceholder(LuaState* state, CInt idx) @cname("luarequire_lockplaceholder");
extern fn void populateplaceholder(LuaState* state, CInt placeholderIdx, CInt resultIdx) @cname("luarequire_populateplaceholder");
extern fn void createplaceholder(LuaState* state) @cname("luarequire_createplaceholder");
