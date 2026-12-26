module luau;

import luau::raw;

excuse {
    COMPILE_ERROR,
    RUNTIME_ERROR,
    STOPPED,
    FILE_ERROR,
    WRONG_TYPE,
    FAILED
}

const String DEFAULT_CHUNKNAME = "=stdin";

alias StopFn = fn bool(void* context);

struct State {
    raw::LuaState* raw;
    Shared* shared;
    CInt args;
}

struct Function {
    CInt ref;
}

fn State? create(Allocator allocator = mem) {
    raw::enableFeatures();
    Shared* shared = alloc::new_try(allocator, Shared)!;
    shared.allocator = allocator;

    raw::LuaState* rawState = raw::newstate(&allocate, shared);
    if (!rawState) {
        alloc::free(allocator, shared);
        return mem::OUT_OF_MEMORY~;
    }
    raw::callbacks(rawState).userdata = shared;

    State state = { rawState, shared, 0 };
    if (catch reason = state.protect(&setupProtected, null)) {
        state.free();
        return reason~;
    }
    return state;
}

fn void State.free(&self) {
    Allocator allocator = self.shared.allocator;
    raw::close(self.raw);
    self.shared.freeText(self.shared.error);
    self.shared.freeText(self.shared.traceback);
    self.shared.freeText(self.shared.message);
    alloc::free(allocator, self.shared);
    *self = {};
}

fn String State.getError(&self) => self.shared.error;

fn String State.getTraceback(&self) => self.shared.traceback;

fn void State.setStop(&self, StopFn stop, void* context = null) {
    self.shared.stop = stop;
    self.shared.stopContext = context;
    raw::callbacks(self.raw).interrupt = stop ? &interrupt : null;
}

fn void? State.run(&self, String source, String chunkname = DEFAULT_CHUNKNAME) {
    Call call = self.startSource(source, chunkname)!;
    self.finish(&call);
}

fn void? State.runFile(&self, String path) {
    Call call = self.startFile(path)!;
    self.finish(&call);
}

macro State.eval(&self, $Type, String source, String chunkname = DEFAULT_CHUNKNAME) {
    Call call = self.startSource(source, chunkname)!;
    defer self.finish(&call);
    return self.result($Type, &call);
}

macro State.evalFile(&self, $Type, String path) {
    Call call = self.startFile(path)!;
    defer self.finish(&call);
    return self.result($Type, &call);
}

macro State.call(&self, $Type, Function function, ...) {
    Call call;
    @pool() {
        Value[$vaarg.len + 1] values;
        $for var $i = 0; $i < $vaarg.len; $i++:
            values[$i] = box(@tclone($vaarg[$i]));
        $endfor
        call = self.startCall(function, values[:$vaarg.len])!;
    };
    defer self.finish(&call);
    $if $Type::typeid != void::typeid:
        return self.result($Type, &call);
    $endif
}

fn void State.release(&self, Function function) {
    raw::unref(self.raw, function.ref);
}

macro void? State.setGlobal(&self, String name, value) {
    Value boxed = box(&value);
    self.setGlobalValue(name, &boxed)!;
}

macro void? State.setFunction(&self, String name, $func) {
    Value boxed = { .kind = NATIVE, .native = bind($func) };
    self.setGlobalValue(name, &boxed)!;
}

macro void? State.setMethod(&self, $Type, String name, $func) {
    self.setMethodValue(typeInfo($Type), name, bind($func))!;
}

fn int State.argCount(&self) => self.args;

macro State.arg(&self, $Type, int index) {
    $switch:
        $case $Type::typeid == bool::typeid:
            if (!raw::isboolean(self.raw, self.argIndex(index))) return self.wrongArg(index, "boolean")~;
            return raw::toboolean(self.raw, index) != 0;
        $case isNumber($Type):
            CInt valid;
            double number = raw::tonumberx(self.raw, self.argIndex(index), &valid);
            if (!valid) return self.wrongArg(index, "number")~;
            $if $Type::kind == FLOAT:
                return ($Type)number;
            $else
                if (!fits($Type, number)) return self.outOfRange(index)~;
                return ($Type)number;
            $endif
        $case $Type::typeid == String::typeid:
            usz len;
            ZString text = raw::tolstring(self.raw, self.argIndex(index), &len);
            if (!text) return self.wrongArg(index, "string")~;
            return (String)((char*)text)[:(sz)len];
        $default:
            var $Result = $Type;
            $Result? value = self.get($Type, self.argIndex(index));
            if (catch reason = value) return (reason == WRONG_TYPE ? self.wrongArg(index, typeName($Type)) : reason)~;
            return value;
    $endswitch
}

macro State.argOr(&self, int index, fallback) {
    if (raw::isnoneornil(self.raw, self.argIndex(index))) return fallback;
    return self.arg($Typeof(fallback), index);
}

macro State.argField(&self, $Type, int index, String name) {
    self.pushArgField(index, name)!;
    defer raw::pop(self.raw, 1);
    $Type? value = self.get($Type, -1);
    if (catch value) return self.wrongField(name, typeName($Type))~;
    return value;
}

macro State.argFieldOr(&self, int index, String name, fallback) {
    var $Type = $Typeof(fallback);
    self.pushArgField(index, name)!;
    defer raw::pop(self.raw, 1);
    if (raw::isnil(self.raw, -1)) return fallback;
    $Type? value = self.get($Type, -1);
    if (catch value) return self.wrongField(name, typeName($Type))~;
    return value;
}

macro State.get(&self, $Type, int index) {
    $switch:
        $case $Type::typeid == bool::typeid:
            if (!raw::isboolean(self.raw, index)) return WRONG_TYPE~;
            return raw::toboolean(self.raw, index) != 0;
        $case isNumber($Type):
            if (raw::type(self.raw, index) != raw::Type.NUMBER) return WRONG_TYPE~;
            double number = raw::tonumber(self.raw, index);
            $if $Type::kind != FLOAT:
                if (!fits($Type, number)) return WRONG_TYPE~;
            $endif
            return ($Type)number;
        $case $Type::typeid == String::typeid:
            if (raw::type(self.raw, index) != raw::Type.STRING) return WRONG_TYPE~;
            usz len;
            ZString text = raw::tolstring(self.raw, index, &len);
            return (String)((char*)text)[:(sz)len];
        $case $Type::typeid == float[<3>]::typeid:
            float* vector = raw::tovector(self.raw, index);
            if (!vector) return WRONG_TYPE~;
            return (float[<3>]){ vector[0], vector[1], vector[2] };
        $case $Type::typeid == Function::typeid:
            return self.getFunction(index);
        $case isObjectPointer($Type):
            Object* object = self.getObject($Type::inner, index);
            if (!object) return WRONG_TYPE~;
            return ($Type)object.ptr;
        $case $Type::kind == STRUCT:
            Object* object = self.getObject($Type::typeid, index);
            if (!object) return WRONG_TYPE~;
            return *($Type*)object.ptr;
        $default:
            $error "luau: unsupported type " +++ $Type::name;
    $endswitch
}

macro void State.push(&self, value) {
    Value boxed = box(&value);
    pushValue(self.raw, self.shared, &boxed);
}

macro void State.pushFunction(&self, String name, $func) {
    Value boxed = { .kind = NATIVE, .native = bind($func), .name = name };
    pushValue(self.raw, self.shared, &boxed);
}

fn fault State.fail(&self, String format, args...) @format(1) {
    Shared* shared = self.shared;
    @pool() {
        shared.setMessage(string::tformat(format, ...args));
    };
    return FAILED;
}
