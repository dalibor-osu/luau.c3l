module luau @private;

import luau::raw;
import luau::rawlib;
import std::math;

const CInt TYPE_LIMIT = raw::UTAG_LIMIT - 1;
const sz OBJECT_SIZE = 16;
const String NO_MEMORY = "not enough memory";

struct Shared {
    Allocator allocator;
    String error;
    String traceback;
    StopFn stop;
    void* stopContext;
    bool stopped;
    int depth;
    fault pending;
    CInt pendingArg;
    ZString pendingType;
    String message;
    typeid[TYPE_LIMIT] types;
    CInt typeCount;
    raw::LuaState* stash;
}

struct TypeInfo {
    typeid type;
    String name;
}

struct Object {
    void* ptr;
}

enum ValueKind {
    BOOL,
    NUMBER,
    STRING,
    VECTOR,
    FUNCTION,
    NATIVE,
    COPY,
    POINTER
}

struct Value {
    ValueKind kind;
    String name;
    TypeInfo type;
    sz size;
    union {
        bool boolean;
        double number;
        String string;
        float[<3>] vector;
        Function function;
        raw::CFunction native;
        void* ptr;
    }
}

struct Call {
    raw::LuaState* thread;
    CInt ref;
}

macro bool isNumber($Type) @const {
    return $Type::kind == SIGNED_INT ||| $Type::kind == UNSIGNED_INT ||| $Type::kind == FLOAT;
}

macro bool isObjectPointer($Type) @const {
    $if $Type::kind == POINTER:
        return $Type::inner.kind == STRUCT;
    $else
        return false;
    $endif
}

macro String typeName($Type) @const {
    $switch:
        $case $Type::typeid == bool::typeid: return "boolean";
        $case isNumber($Type): return "number";
        $case $Type::typeid == String::typeid: return "string";
        $case $Type::typeid == float[<3>]::typeid: return "vector";
        $case $Type::typeid == Function::typeid: return "function";
        $case isObjectPointer($Type): return $Type::inner.name;
        $default: return $Type::name;
    $endswitch
}

macro TypeInfo typeInfo($Type) {
    $assert $Type::kind == STRUCT : "luau: only structs can be exposed to scripts";
    $assert $Type::alignment <= OBJECT_SIZE : "luau: the type is overaligned";
    return { $Type::typeid, $Type::name };
}

macro bool fits($Type, double number) {
    double whole = math::trunc(number);
    return whole >= (double)$Type::min && whole < (double)$Type::max + 1;
}

macro Value box(value_ref) {
    var $Type = $Typeof(*value_ref);
    $switch:
        $case $Type::typeid == bool::typeid:
            return { .kind = BOOL, .boolean = *value_ref };
        $case isNumber($Type):
            return { .kind = NUMBER, .number = (double)*value_ref };
        $case $defined((String)*value_ref):
            return { .kind = STRING, .string = (String)*value_ref };
        $case $Type::typeid == float[<3>]::typeid:
            return { .kind = VECTOR, .vector = *value_ref };
        $case $Type::typeid == Function::typeid:
            return { .kind = FUNCTION, .function = *value_ref };
        $case isObjectPointer($Type):
            var $Inner = $Typefrom($Type::inner);
            return { .kind = POINTER, .type = typeInfo($Inner), .ptr = *value_ref };
        $case $Type::kind == STRUCT:
            return { .kind = COPY, .type = typeInfo($Type), .size = $Type::size, .ptr = value_ref };
        $default:
            $error "luau: unsupported type " +++ $Type::name;
    $endswitch
}

macro raw::CFunction bind($func) {
    return fn CInt(raw::LuaState* rawState) {
        CInt count = invoke(rawState, $func);
        if (count < 0) raiseError(rawState);
        return count;
    };
}

macro CInt invoke(raw::LuaState* rawState, $func) {
    var $Fn = $Typeof($func);
    var $Result = $Typefrom($Fn::returns);
    var $optional = $Result::kind == OPTIONAL;
    $if $optional:
        $Result = $Typefrom($Result::inner);
    $endif

    State state = { rawState, sharedOf(rawState), raw::gettop(rawState) };
    state.shared.clearPending();
    $if !$Fn::params.len:
        return @deliver(&state, $func(), $Result, $optional, false);
    $else
        $Typefrom($Fn::param_struct) args;
        var $index = 1;
        $foreach $param : $Fn::params:
            var $Param = $Typefrom($param.type);
            $if $Param::typeid == State*::typeid:
                args.$eval($param.name) = &state;
            $else
                {
                    $Param? value = state.arg($Param, $index);
                    if (catch reason = value) {
                        $foreach $received : $Fn::params:
                            $if $Typefrom($received.type)::typeid == Function::typeid:
                                if (args.$eval($received.name).ref) state.release(args.$eval($received.name));
                            $endif
                        $endforeach
                        return state.shared.failWith(reason);
                    }
                    args.$eval($param.name) = value;
                }
                $index++;
            $endif
        $endforeach
        var $manual = $Result::typeid == int::typeid &&& $Fn::params.len == 1 &&& $index == 1;
        return @deliver(&state, $func(...args), $Result, $optional, $manual);
    $endif
}

macro CInt @deliver(State* state, #call, $Result, bool $optional, bool $manual) {
    $switch:
        $case $Result::typeid == void::typeid &&& $optional:
            if (catch reason = #call) return state.shared.failWith(reason);
            return 0;
        $case $Result::typeid == void::typeid:
            #call;
            return 0;
        $default:
            $Result? result = #call;
            if (catch reason = result) return state.shared.failWith(reason);
            $if $manual:
                assert(result >= 0, "luau: a function returned a negative result count");
                return (CInt)result;
            $else
                state.push(result);
                return 1;
            $endif
    $endswitch
}

macro State.result(&self, $Type, Call* call) {
    State results = { call.thread, self.shared, 0 };
    $switch:
        $case $Type::typeid == String::typeid:
            String? text = results.get(String, 1);
            if (catch text) return self.wrongResult("string")~;
            return text.tcopy();
        $case isObjectPointer($Type):
            Object* object = results.getObject($Type::inner, 1);
            if (!object || object.isCopy()) return self.wrongResult("lent " +++ typeName($Type))~;
            return ($Type)object.ptr;
        $default:
            $Type? value = results.get($Type, 1);
            if (catch reason = value) return (reason == WRONG_TYPE ? self.wrongResult(typeName($Type)) : reason)~;
            return value;
    $endswitch
}

fn Shared* sharedOf(raw::LuaState* rawState) => raw::callbacks(rawState).userdata;

fn bool Object.isCopy(&self) => self.ptr == (void*)self + OBJECT_SIZE;

fn void Shared.setText(&self, String* target, String text) {
    String old = *target;
    *target = "";
    if (text.len) {
        if (try copy = alloc::malloc_try(self.allocator, text.len)) {
            mem::copy(copy, text.ptr, text.len);
            *target = (String)((char*)copy)[:text.len];
        } else {
            *target = NO_MEMORY;
        }
    }
    self.freeText(old);
}

fn void Shared.freeText(&self, String text) {
    if (text.len && text.ptr != NO_MEMORY.ptr) alloc::free(self.allocator, text.ptr);
}

fn void Shared.setMessage(&self, String message) => self.setText(&self.message, message);

fn void Shared.setError(&self, String message, String traceback = "") {
    self.setText(&self.error, message);
    self.setText(&self.traceback, traceback);
}

fn void Shared.clearPending(&self) {
    self.pendingArg = 0;
    self.setMessage("");
}

fn CInt Shared.failWith(&self, fault reason) {
    self.pending = reason;
    return -1;
}

fn fault State.wrongArg(&self, CInt index, String expected) {
    self.shared.pendingArg = index;
    self.shared.pendingType = (ZString)expected.ptr;
    return WRONG_TYPE;
}

fn fault State.outOfRange(&self, CInt index) {
    self.shared.pendingArg = index;
    self.shared.pendingType = null;
    return WRONG_TYPE;
}

fn fault State.wrongField(&self, String name, String expected) {
    self.fail("invalid field '%s' (%s expected)", name, expected);
    self.shared.pendingArg = 0;
    return WRONG_TYPE;
}

fn fault State.wrongResult(&self, String expected) {
    @pool() {
        self.shared.setError(string::tformat("invalid result (%s expected)", expected));
    };
    self.shared.setMessage(self.shared.error);
    self.shared.pendingArg = 0;
    return WRONG_TYPE;
}

fn void raiseError(raw::LuaState* rawState) @noreturn {
    Shared* shared = sharedOf(rawState);
    raw::rawcheckstack(rawState, 3);

    fault pending = shared.pending;
    if (pending == COMPILE_ERROR || pending == RUNTIME_ERROR || pending == STOPPED || pending == FILE_ERROR) {
        raw::pushliteral(rawState, shared.error);
        raw::error(rawState);
    }

    String text = pending.description;
    if (pending == WRONG_TYPE) {
        CInt index = shared.pendingArg;
        shared.pendingArg = 0;
        if (index && shared.pendingType) rawlib::typeerrorL(rawState, index, shared.pendingType);
        if (index) rawlib::argerrorL(rawState, index, "number is out of range");
    }
    if ((pending == WRONG_TYPE || pending == FAILED) && shared.message.len) text = shared.message;

    rawlib::where(rawState, 1);
    raw::pushliteral(rawState, text);
    raw::concat(rawState, 2);
    raw::error(rawState);
}

fn void* allocate(void* ud, void* ptr, usz osize, usz nsize) {
    Allocator allocator = ((Shared*)ud).allocator;
    if (!nsize) {
        if (ptr) alloc::free(allocator, ptr);
        return null;
    }
    if (!ptr) return alloc::malloc_try(allocator, (sz)nsize) ?? null;
    return alloc::realloc_try(allocator, ptr, (sz)nsize) ?? null;
}

fn void interrupt(raw::LuaState* rawState, CInt gc) {
    if (gc >= 0) return;
    Shared* shared = sharedOf(rawState);
    if (!shared.stopped) {
        if (!shared.stop || !shared.stop(shared.stopContext)) return;
        shared.stopped = true;
    }
    raw::rawcheckstack(rawState, 1);
    rawlib::errorL(rawState, "script stopped");
}

fn void? State.protect(&self, raw::CFunction func, void* args) {
    CInt status = raw::cpcall(self.raw, func, args);
    if (status == raw::Status.OK) return;
    ZString message = raw::tostring(self.raw, -1);
    self.shared.setError(message ? message.str_view() : "unknown error");
    raw::pop(self.raw, 1);
    return status == raw::Status.ERRMEM ? mem::OUT_OF_MEMORY~ : RUNTIME_ERROR~;
}

fn CInt setupProtected(raw::LuaState* rawState) {
    rawlib::openlibs(rawState);
    raw::openToolGlobals(rawState);
    rawlib::sandbox(rawState);

    Shared* shared = sharedOf(rawState);
    shared.stash = raw::newthread(rawState);
    raw::ref(rawState, -1);
    return 0;
}

fn void newThread(raw::LuaState* rawState, Call* call) {
    raw::LuaState* main = raw::mainthread(rawState);
    call.thread = raw::newthread(main);
    if (main != rawState) raw::xmove(main, rawState, 1);
    call.ref = raw::ref(rawState, -1);
    raw::pop(rawState, 1);
}

struct LoadArgs {
    Call call;
    String source;
    ZString name;
    bool isFile;
    CInt status;
}

fn CInt loadProtected(raw::LuaState* rawState) {
    LoadArgs* args = raw::touserdata(rawState, 1);
    newThread(rawState, &args.call);
    raw::LuaState* thread = args.call.thread;
    rawlib::sandboxthread(thread);
    if (args.isFile) {
        args.status = raw::loadFile(thread, args.name);
    } else {
        args.status = raw::loadString(thread, args.source.ptr, (usz)args.source.len, args.name);
    }
    return 0;
}

fn Call? State.startSource(&self, String source, String chunkname) {
    @pool() {
        LoadArgs args = { .source = source, .name = chunkname.zstr_tcopy() };
        return self.start(&args);
    };
}

fn Call? State.startFile(&self, String path) {
    @pool() {
        LoadArgs args = { .name = path.zstr_tcopy(), .isFile = true };
        return self.start(&args);
    };
}

fn Call? State.start(&self, LoadArgs* args) {
    defer catch self.finish(&args.call);
    self.protect(&loadProtected, args)!;
    if (args.status != raw::Status.OK) {
        self.captureError(args.call.thread, false);
        switch (args.status) {
            case raw::Status.ERRMEM: return mem::OUT_OF_MEMORY~;
            case raw::Status.ERRSYNTAX: return COMPILE_ERROR~;
            default: return FILE_ERROR~;
        }
    }
    self.resume(args.call.thread, 0)!;
    return args.call;
}

struct CallArgs {
    Call call;
    Function function;
    Value[] values;
}

fn CInt callProtected(raw::LuaState* rawState) {
    CallArgs* args = raw::touserdata(rawState, 1);
    newThread(rawState, &args.call);
    raw::LuaState* thread = args.call.thread;
    CInt count = (CInt)args.values.len + 1;
    raw::rawcheckstack(rawState, count);
    raw::getref(rawState, args.function.ref);
    foreach (&value : args.values) pushValue(rawState, sharedOf(rawState), value);
    raw::rawcheckstack(thread, count);
    raw::xmove(rawState, thread, count);
    return 0;
}

fn Call? State.startCall(&self, Function function, Value[] values) {
    CallArgs args = { .function = function, .values = values };
    defer catch self.finish(&args.call);
    self.protect(&callProtected, &args)!;
    self.resume(args.call.thread, (CInt)values.len)!;
    return args.call;
}

fn void State.finish(&self, Call* call) {
    if (call.ref) raw::unref(self.raw, call.ref);
    *call = {};
}

fn void? State.resume(&self, raw::LuaState* thread, CInt argCount) {
    Shared* shared = self.shared;
    if (!shared.depth) shared.stopped = false;
    shared.depth++;
    CInt status = raw::resume(thread, self.raw, argCount);
    shared.depth--;

    bool stopped = shared.stopped;
    if (!shared.depth) shared.stopped = false;

    switch {
        case stopped && status == raw::Status.OK:
            shared.setError("script stopped");
            return STOPPED~;
        case status == raw::Status.OK:
            return;
        case status == raw::Status.YIELD:
        case status == raw::Status.BREAK:
            shared.setError("thread yielded unexpectedly");
            return RUNTIME_ERROR~;
        case status == raw::Status.ERRMEM:
            shared.setError(NO_MEMORY);
            return mem::OUT_OF_MEMORY~;
        default:
            self.captureError(thread, true);
            return stopped ? STOPPED~ : RUNTIME_ERROR~;
    }
}

struct ErrorArgs {
    raw::LuaState* thread;
    bool withTraceback;
}

fn CInt captureProtected(raw::LuaState* rawState) {
    ErrorArgs* args = raw::touserdata(rawState, 1);
    raw::LuaState* thread = args.thread;

    String message;
    if (raw::type(thread, -1) == raw::Type.STRING) {
        message = raw::tostring(thread, -1).str_view();
    } else {
        raw::pushfstring(rawState, "error object is a %s value", rawlib::typename(thread, -1));
        message = raw::tostring(rawState, -1).str_view();
    }

    String traceback;
    if (args.withTraceback) {
        rawlib::traceback(rawState, thread, null, 0);
        traceback = raw::tostring(rawState, -1).str_view();
    }
    sharedOf(rawState).setError(message, traceback);
    return 0;
}

fn void State.captureError(&self, raw::LuaState* thread, bool withTraceback) {
    ErrorArgs args = { thread, withTraceback };
    (void)self.protect(&captureProtected, &args);
}

struct GlobalArgs {
    ZString name;
    Value* value;
}

fn CInt setGlobalProtected(raw::LuaState* rawState) {
    GlobalArgs* args = raw::touserdata(rawState, 1);
    raw::LuaState* main = raw::mainthread(rawState);
    raw::rawcheckstack(main, 1);
    raw::pushvalue(main, raw::GLOBALSINDEX);
    if (main != rawState) raw::xmove(main, rawState, 1);
    pushValue(rawState, sharedOf(rawState), args.value);
    raw::setreadonly(rawState, -2, 0);
    raw::rawsetfield(rawState, -2, args.name);
    raw::setreadonly(rawState, -1, 1);
    return 0;
}

fn void? State.setGlobalValue(&self, String name, Value* value) {
    @pool() {
        value.name = name;
        GlobalArgs args = { name.zstr_tcopy(), value };
        if (catch reason = self.protect(&setGlobalProtected, &args)) {
            self.lockGlobals();
            return reason~;
        }
    };
}

fn void State.lockGlobals(&self) {
    raw::LuaState* stash = self.shared.stash;
    raw::pushvalue(raw::mainthread(self.raw), raw::GLOBALSINDEX);
    raw::xmove(raw::mainthread(self.raw), stash, 1);
    raw::setreadonly(stash, -1, 1);
    raw::pop(stash, 1);
}

fn void State.lockType(&self, typeid type) {
    CInt tag = findTag(self.shared, type);
    if (!tag) return;
    raw::LuaState* stash = self.shared.stash;
    raw::getuserdatametatable(stash, tag);
    raw::setreadonly(stash, -1, 1);
    raw::rawgeti(stash, -1, 1);
    if (raw::istable(stash, -1)) raw::setreadonly(stash, -1, 1);
    raw::pop(stash, 2);
}

struct MethodArgs {
    TypeInfo type;
    ZString name;
    raw::CFunction func;
}

fn CInt setMethodProtected(raw::LuaState* rawState) {
    MethodArgs* args = raw::touserdata(rawState, 1);
    raw::getuserdatametatable(rawState, typeTag(rawState, sharedOf(rawState), args.type));
    if (!args.name.str_view().starts_with("__")) raw::rawgeti(rawState, -1, 1);
    raw::setreadonly(rawState, -1, 0);
    raw::pushcfunction(rawState, args.func, args.name);
    raw::rawsetfield(rawState, -2, args.name);
    raw::setreadonly(rawState, -1, 1);
    return 0;
}

fn void? State.setMethodValue(&self, TypeInfo type, String name, raw::CFunction func) {
    @pool() {
        MethodArgs args = { type, name.zstr_tcopy(), func };
        if (catch reason = self.protect(&setMethodProtected, &args)) {
            self.lockType(type.type);
            return reason~;
        }
    };
}

fn CInt findTag(Shared* shared, typeid type) {
    foreach (i, known : shared.types[:shared.typeCount]) {
        if (known == type) return (CInt)i + 1;
    }
    return 0;
}

fn CInt typeTag(raw::LuaState* rawState, Shared* shared, TypeInfo type) {
    if (CInt tag = findTag(shared, type.type)) return tag;
    if (shared.typeCount == TYPE_LIMIT) rawlib::errorL(rawState, "too many exposed types");

    raw::createtable(rawState, 1, 4);
    raw::pushliteral(rawState, type.name);
    raw::rawsetfield(rawState, -2, "__type");
    raw::pushcfunction(rawState, &objectEquals, "__eq");
    raw::rawsetfield(rawState, -2, "__eq");
    raw::newtable(rawState);
    raw::setreadonly(rawState, -1, 1);
    raw::pushvalue(rawState, -1);
    raw::rawseti(rawState, -3, 1);
    raw::rawsetfield(rawState, -2, "__index");
    raw::setreadonly(rawState, -1, 1);

    CInt tag = shared.typeCount + 1;
    raw::setuserdatametatable(rawState, tag);
    shared.types[shared.typeCount++] = type.type;
    return tag;
}

fn CInt objectEquals(raw::LuaState* rawState) {
    Object* a = raw::touserdata(rawState, 1);
    Object* b = raw::touserdata(rawState, 2);
    CInt tag = raw::userdatatag(rawState, 1);
    bool same = a && b && tag > 0 && tag == raw::userdatatag(rawState, 2) && a.ptr == b.ptr;
    raw::pushboolean(rawState, (CInt)same);
    return 1;
}

fn void pushValue(raw::LuaState* rawState, Shared* shared, Value* value) {
    raw::rawcheckstack(rawState, 6);
    switch (value.kind) {
        case BOOL:
            raw::pushboolean(rawState, (CInt)value.boolean);
        case NUMBER:
            raw::pushnumber(rawState, value.number);
        case STRING:
            raw::pushliteral(rawState, value.string);
        case VECTOR:
            raw::pushvector(rawState, value.vector[0], value.vector[1], value.vector[2]);
        case FUNCTION:
            raw::getref(rawState, value.function.ref);
        case NATIVE:
            raw::pushliteral(rawState, value.name);
            raw::pushcfunction(rawState, value.native, raw::tostring(rawState, -1));
            raw::remove(rawState, -2);
        case COPY:
            Object* object = pushObject(rawState, shared, value.type, value.size);
            object.ptr = (void*)object + OBJECT_SIZE;
            mem::copy(object.ptr, value.ptr, value.size);
        case POINTER:
            if (!value.ptr) {
                raw::pushnil(rawState);
                return;
            }
            pushObject(rawState, shared, value.type, 0).ptr = value.ptr;
    }
}

fn Object* pushObject(raw::LuaState* rawState, Shared* shared, TypeInfo type, sz size) {
    CInt tag = typeTag(rawState, shared, type);
    return raw::newuserdatataggedwithmetatable(rawState, (usz)(OBJECT_SIZE + size), tag);
}

fn Object* State.getObject(&self, typeid type, CInt index) {
    CInt tag = findTag(self.shared, type);
    return tag ? raw::touserdatatagged(self.raw, index, tag) : null;
}

fn CInt refProtected(raw::LuaState* rawState) {
    CInt* ref = raw::touserdata(rawState, 1);
    raw::xpush(sharedOf(rawState).stash, rawState, -1);
    *ref = raw::ref(rawState, -1);
    return 0;
}

fn Function? State.getFunction(&self, CInt index) {
    if (!raw::isfunction(self.raw, index)) return WRONG_TYPE~;
    raw::LuaState* stash = self.shared.stash;
    raw::xpush(self.raw, stash, index);
    defer raw::pop(stash, 1);
    CInt ref;
    self.protect(&refProtected, &ref)!;
    return { ref };
}

fn CInt State.argIndex(&self, CInt index) => index < 1 || index > self.args ? raw::MAXCSTACK : index;

fn void? State.pushArgField(&self, CInt index, String name) {
    if (!raw::istable(self.raw, self.argIndex(index))) return self.wrongArg(index, "table")~;
    raw::rawcheckstack(self.raw, 1);
    raw::pushliteral(self.raw, name);
    raw::rawget(self.raw, index);
}
