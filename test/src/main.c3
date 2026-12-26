module luau_test;

import luau;
import std::thread;

struct Sprite {
    double x;
    double y;
}

struct Color {
    char r;
    char g;
    char b;
}

excuse BAD_INPUT;

int deferCount;

fn void Sprite.move(Sprite* self, double x, double y) {
    self.x += x;
    self.y += y;
}

fn double Sprite.getX(Sprite* self) => self.x;
fn Sprite Sprite.add(Sprite a, Sprite b) => { a.x + b.x, a.y + b.y };
fn Color makeColor(char r, char g, char b) => { r, g, b };
fn int Color.sum(Color* self) => (int)self.r + self.g + self.b;

fn double add(double a, double b) => a + b;
fn String greet(String name, bool loud) => loud ? "HELLO" : name;
fn float[<3>] scale(float[<3>] v, float by) => v * (float[<3>])by;

fn int? checked(int value) {
    defer deferCount++;
    if (value < 0) return BAD_INPUT~;
    return value;
}

fn void? explained(luau::State* state, int value) {
    defer deferCount++;
    if (value < 0) return state.fail("value must be positive, got %d", value)~;
}

fn int? manual(luau::State* state) {
    defer deferCount++;
    double a = state.arg(double, 1)!;
    double b = state.argOr(2, 10.0)!;
    state.push(a + b);
    state.push(state.argCount());
    return 2;
}

fn int? options(luau::State* state) {
    String name = state.argField(String, 1, "name")!;
    int size = state.argFieldOr(1, "size", 7)!;
    state.push(name);
    state.push(size);
    return 2;
}

fn int? callTwice(luau::State* state) {
    defer deferCount++;
    luau::Function function = state.arg(luau::Function, 1)!;
    defer state.release(function);
    double first = state.call(double, function, 1)!;
    double second = state.call(double, function, first)!;
    state.push(second);
    return 1;
}

macro void @withState(; @body(luau::State* state)) {
    luau::State state = luau::create(mem)!!;
    defer state.free();
    @body(&state);
}

macro void expectError(luau::State* state, String source, fault expected, String message) {
    fault reason = @catch(state.run(source));
    test::eq(reason, expected);
    test::eq(state.getError(), message);
}

fn void runs_a_script_from_a_string() @test {
    @withState(; luau::State* state) {
        state.run("local x: number = 1 + 1")!!;
        test::eq(state.eval(double, "return 1.5 * 2")!!, 3.0);
        test::eq(state.eval(int, "return 42")!!, 42);
        test::eq(state.eval(bool, "return true")!!, true);
        test::eq(state.eval(String, "return 'a' .. 'b'")!!, "ab");
        test::eq(state.eval(float[<3>], "return vector.create(1, 2, 3)")!!, (float[<3>]){ 1, 2, 3 });
    };
}

fn void rejects_a_result_of_the_wrong_type() @test {
    @withState(; luau::State* state) {
        test::@error(state.eval(double, "return 'text'"), luau::WRONG_TYPE);
        test::eq(state.getError(), "invalid result (number expected)");
        test::@error(state.eval(double, "return"), luau::WRONG_TYPE);
        test::@error(state.eval(char, "return 256"), luau::WRONG_TYPE);
        test::@error(state.eval(char, "return -1"), luau::WRONG_TYPE);
        test::@error(state.eval(int, "return 0/0"), luau::WRONG_TYPE);
        test::eq(state.eval(int, "return -2147483648")!!, int::min);
        test::eq(state.eval(int, "return 2147483647")!!, int::max);
        test::@error(state.eval(int, "return 2147483648"), luau::WRONG_TYPE);
        test::@error(state.eval(long, "return 2^63"), luau::WRONG_TYPE);
        test::eq(state.eval(long, "return -2^63")!!, long::min);
    };
}

fn void calls_c3_functions() @test {
    @withState(; luau::State* state) {
        state.setFunction("add", &add)!!;
        state.setFunction("greet", &greet)!!;
        state.setFunction("scale", &scale)!!;
        test::eq(state.eval(double, "return add(2, 3)")!!, 5.0);
        test::eq(state.eval(double, "return add('2', 3)")!!, 5.0);
        test::eq(state.eval(String, "return greet('Ann', false) .. greet('Ann', true)")!!, "AnnHELLO");
        test::eq(state.eval(float[<3>], "return scale(vector.create(1, 2, 3), 2)")!!, (float[<3>]){ 2, 4, 6 });
    };
}

fn void manual_functions_read_arguments_and_push_results() @test {
    @withState(; luau::State* state) {
        state.setFunction("manual", &manual)!!;
        state.setFunction("options", &options)!!;
        test::eq(state.eval(String, "return table.concat({ manual(1) }, ' ')")!!, "11 1");
        test::eq(state.eval(String, "return table.concat({ manual(1, 2) }, ' ')")!!, "3 2");
        test::eq(state.eval(String, "return table.concat({ options({ name = 'a' }) }, ' ')")!!, "a 7");
        test::eq(state.eval(String, "return table.concat({ options({ name = 'a', size = 9 }) }, ' ')")!!, "a 9");
        expectError(state, "manual()", luau::RUNTIME_ERROR, "stdin:1: missing argument #1 to 'manual' (number expected)");
        expectError(state, "options(1)", luau::RUNTIME_ERROR, "stdin:1: invalid argument #1 to 'options' (table expected, got number)");
        expectError(state, "options({})", luau::RUNTIME_ERROR, "stdin:1: invalid field 'name' (string expected)");
    };
}

fn void reports_compile_errors() @test {
    @withState(; luau::State* state) {
        expectError(state, "local x =\n\nlocal", luau::COMPILE_ERROR, "stdin:3: Expected identifier when parsing expression, got 'local'");
        test::eq(state.eval(int, "return 1")!!, 1);
    };
}

fn void reports_runtime_errors() @test {
    @withState(; luau::State* state) {
        expectError(state, "local t = nil\nt.x = 1", luau::RUNTIME_ERROR, "stdin:2: attempt to index nil with 'x'");
        expectError(state, "error('mine')", luau::RUNTIME_ERROR, "stdin:1: mine");
        expectError(state, "error({})", luau::RUNTIME_ERROR, "error object is a table value");
        expectError(state, "coroutine.yield()", luau::RUNTIME_ERROR, "thread yielded unexpectedly");
        test::@error(state.run("local function f()\n    error('deep')\nend\nf()"), luau::RUNTIME_ERROR);
        test::@check(state.getTraceback().contains("stdin:2 function f"));
        test::@check(state.getTraceback().contains("stdin:4"));
        test::eq(state.eval(int, "return 1")!!, 1);
    };
}

fn void errors_from_c3_functions_run_defers() @test {
    @withState(; luau::State* state) {
        state.setFunction("add", &add)!!;
        state.setFunction("checked", &checked)!!;
        state.setFunction("explained", &explained)!!;
        state.setFunction("manual", &manual)!!;
        deferCount = 0;
        expectError(state, "checked(-1)", luau::RUNTIME_ERROR, "stdin:1: luau_test::BAD_INPUT");
        expectError(state, "explained(-5)", luau::RUNTIME_ERROR, "stdin:1: value must be positive, got -5");
        expectError(state, "manual({})", luau::RUNTIME_ERROR, "stdin:1: invalid argument #1 to 'manual' (number expected, got table)");
        test::eq(deferCount, 3);
        expectError(state, "add(1)", luau::RUNTIME_ERROR, "stdin:1: missing argument #2 to 'add' (number expected)");
        expectError(state, "checked(1e20)", luau::RUNTIME_ERROR, "stdin:1: invalid argument #1 to 'checked' (number is out of range)");
        test::eq(state.eval(String, "local ok, message = pcall(checked, -1) return message")!!, "luau_test::BAD_INPUT");
    };
}

fn void lends_objects_to_scripts() @test {
    @withState(; luau::State* state) {
        Sprite sprite = { 1, 2 };
        state.setMethod(Sprite, "move", &Sprite.move)!!;
        state.setMethod(Sprite, "getX", &Sprite.getX)!!;
        state.setGlobal("sprite", &sprite)!!;
        state.run("for i = 1, 10 do sprite:move(1, 2) end")!!;
        test::eq(sprite.x, 11.0);
        test::eq(sprite.y, 22.0);
        sprite.x = 5;
        test::eq(state.eval(double, "return sprite:getX()")!!, 5.0);
        test::eq(state.eval(Sprite*, "return sprite")!!, &sprite);
        test::eq(state.eval(String, "return typeof(sprite)")!!, "Sprite");
        expectError(state, "sprite:move('x', 1)", luau::RUNTIME_ERROR, "stdin:1: invalid argument #2 to 'move' (number expected, got string)");
        expectError(state, "sprite.move(nil, 1, 1)", luau::RUNTIME_ERROR, "stdin:1: invalid argument #1 to 'move' (Sprite expected, got nil)");
        expectError(state, "sprite:missing()", luau::RUNTIME_ERROR, "stdin:1: attempt to call missing method 'missing' of Sprite");
        test::@error(state.run("getmetatable(sprite).__index.move = print"), luau::RUNTIME_ERROR);
        Sprite* none = null;
        state.setGlobal("none", none)!!;
        test::eq(state.eval(bool, "return none == nil")!!, true);
    };
}

fn void gives_scripts_their_own_copies() @test {
    @withState(; luau::State* state) {
        Sprite sprite = { 1, 2 };
        state.setMethod(Sprite, "move", &Sprite.move)!!;
        state.setMethod(Sprite, "__add", &Sprite.add)!!;
        state.setFunction("color", &makeColor)!!;
        state.setMethod(Color, "sum", &Color.sum)!!;
        state.setGlobal("sprite", sprite)!!;
        Sprite moved = state.eval(Sprite, "sprite:move(10, 10) return sprite")!!;
        test::eq(moved.x, 11.0);
        test::eq(sprite.x, 1.0);
        Sprite both = state.eval(Sprite, "return sprite + sprite")!!;
        test::eq(both.y, 24.0);
        test::eq(state.eval(int, "return color(1, 2, 3):sum()")!!, 6);
        test::@error(state.eval(Sprite*, "return sprite"), luau::WRONG_TYPE);
        expectError(state, "sprite.move(color(1, 2, 3), 1, 1)", luau::RUNTIME_ERROR, "stdin:1: invalid argument #1 to 'move' (Sprite expected, got Color)");
        test::eq(state.eval(bool, "return sprite == sprite and color(1, 2, 3) ~= color(1, 2, 3)")!!, true);
        state.run("for i = 1, 100000 do local c = color(1, 2, 3) end")!!;
        test::@check(state.eval(int, "collectgarbage() return collectgarbage('count')")!! < 1024);
    };
}

fn void calls_script_functions() @test {
    @withState(; luau::State* state) {
        luau::Function function = state.eval(luau::Function, "local n = 0 return function(a, b) n += 1 return a .. (b or '') .. n end")!!;
        test::eq(state.call(String, function, "x", 5)!!, "x51");
        test::eq(state.call(String, function, "y")!!, "y2");
        state.call(void, function, "z")!!;
        test::@error(state.call(double, function, "w"), luau::WRONG_TYPE);
        test::@error(state.call(void, function), luau::RUNTIME_ERROR);
        state.release(function);
    };
}

fn void nested_calls_pass_errors_through() @test {
    @withState(; luau::State* state) {
        state.setFunction("callTwice", &callTwice)!!;
        test::eq(state.eval(double, "return callTwice(function(x) return x * 3 end)")!!, 9.0);
        deferCount = 0;
        expectError(state, "callTwice(function(x) error('inner') end)", luau::RUNTIME_ERROR, "stdin:1: inner");
        expectError(state, "callTwice(function(x) return 'text' end)", luau::RUNTIME_ERROR, "stdin:1: invalid result (number expected)");
        test::eq(deferCount, 2);
        test::eq(state.eval(double, "local f f = function(x) return x > 40 and x or callTwice(function(y) return x + 1 end) end return f(1)")!!, 2.0);
        test::@error(state.run("local function f() callTwice(f) end f()"), luau::RUNTIME_ERROR);
        test::eq(state.eval(int, "return 1")!!, 1);
    };
}

fn bool stopAfter(void* context) => --*(int*)context <= 0;

fn void stops_endless_loops() @test {
    @withState(; luau::State* state) {
        state.setFunction("callTwice", &callTwice)!!;
        String[*] sources = {
            "while true do end",
            "while true do pcall(function() while true do end end) end",
            "local function f() return f() end f()",
            "repeat until false",
            "coroutine.wrap(function() while true do end end)()",
            "callTwice(function() while true do end end)",
            "pcall(callTwice, function() while true do end end) while true do end"
        };
        foreach (source : sources) {
            int left = 1000;
            state.setStop(&stopAfter, &left);
            test::@error(state.run(source), luau::STOPPED);
            test::@check(state.getError().contains("script stopped"));
            state.setStop(null);
            test::eq(state.eval(int, "local n = 0 for i = 1, 100 do n += i end return n")!!, 5050);
        }
        int left = 1000;
        state.setStop(&stopAfter, &left);
        test::@error(state.run("pcall(function() while true do end end)"), luau::STOPPED);
    };
}

fn void requires_modules_from_files() @test {
    @withState(; luau::State* state) {
        test::eq(state.evalFile(int, "scripts/main.luau")!!, 9);
        test::eq(state.evalFile(int, "scripts/main")!!, 9);
        test::eq(state.eval(int, "return require('./lib/math2').double(4)", "@scripts/main.luau")!!, 8);
        test::eq(state.eval(int, "return require('./scripts/lib/math2').double(5)")!!, 10);
        test::@error(state.runFile("scripts/none.luau"), luau::FILE_ERROR);
        test::eq(state.getError(), "could not read file 'scripts/none.luau'");
        test::@error(state.runFile("scripts/uses_missing.luau"), luau::RUNTIME_ERROR);
        test::@check(state.getError().contains("missing"));
        test::@error(state.runFile("scripts/uses_broken.luau"), luau::RUNTIME_ERROR);
        test::@check(state.getError().contains("broken.luau:2: attempt to index nil with 'field'"));
        test::@error(state.runFile("scripts/cycle/a.luau"), luau::RUNTIME_ERROR);
    };
}

fn void matches_the_official_tool() @test {
    @withState(; luau::State* state) {
        test::eq(state.evalFile(int, "scripts/uses_exports.luau")!!, 84);
        test::eq(state.eval(int, "if local x = 5 then return x end return 0")!!, 5);
        test::eq(state.eval(int, "return loadstring('return 7')()")!!, 7);
        test::eq(state.eval(bool, "local f, message = loadstring('x x') return f == nil and message ~= nil")!!, true);
        test::@check(state.eval(int, "return collectgarbage('count')")!! > 0);
        test::@error(state.run("string.format = nil"), luau::RUNTIME_ERROR);
        state.run("leaked = 1")!!;
        test::eq(state.eval(bool, "return leaked == nil")!!, true);
    };
}

fn void raw_api_builds_modules() @test {
    @withState(; luau::State* state) {
        raw::pushcfunction(state.raw, &rawrequire::registermodule, "registermodule");
        raw::pushstring(state.raw, "@editor");
        raw::newtable(state.raw);
        state.pushFunction("add", &add);
        raw::setfield(state.raw, -2, "add");
        test::eq(raw::pcall(state.raw, 2, 0, 0), (CInt)raw::Status.OK);
        test::eq(state.eval(int, "return require('@editor').add(1, 2)")!!, 3);
    };
}

struct LimitedAllocator (Allocator) {
    sz left;
}

fn void*? LimitedAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic {
    if (self.left < size) return mem::OUT_OF_MEMORY~;
    self.left -= size;
    return mem.acquire(size, init_type, alignment);
}

fn void*? LimitedAllocator.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic {
    if (self.left < new_size) return mem::OUT_OF_MEMORY~;
    self.left -= new_size;
    return mem.resize(ptr, new_size, alignment);
}

fn void LimitedAllocator.release(&self, void* ptr, bool aligned) @dynamic => mem.release(ptr, aligned);

fn void survives_running_out_of_memory() @test {
    for (sz limit = 1000; limit < 200_000; limit += 5_000) {
        LimitedAllocator allocator = { limit };
        luau::State? state = luau::create(&allocator);
        if (catch reason = state) {
            test::eq(reason, mem::OUT_OF_MEMORY);
            continue;
        }
        fault reason = @catch(state.run("local t = {} while true do table.insert(t, string.rep('x', 1000) .. #t) end"));
        test::eq(reason, mem::OUT_OF_MEMORY);
        allocator.left = sz::max;
        test::eq(state.eval(int, "return 3")!!, 3);
        state.free();
    }
}

fn int withFunction(luau::State* state, luau::Function function, int value) {
    state.release(function);
    return value;
}

fn void releases_functions_when_a_later_argument_is_wrong() @test {
    @withState(; luau::State* state) {
        state.setFunction("withFunction", &withFunction)!!;
        int used = state.eval(int, `
            for i = 1, 1000 do
                local text = string.rep(tostring(i), 10000)
                pcall(withFunction, function() return text end, "wrong")
                withFunction(function() return text end, 1)
            end
            collectgarbage()
            return collectgarbage("count")
        `)!!;
        test::@check(used < 1024, "%d KB still in use", used);
    };
}

fn int? recovers(luau::State* state) {
    if (catch state.arg(double, 1)) {
        state.push("recovered");
        return 1;
    }
    return BAD_INPUT~;
}

fn void a_function_can_recover_from_a_wrong_argument() @test {
    @withState(; luau::State* state) {
        state.setFunction("recovers", &recovers)!!;
        test::eq(state.eval(String, "return recovers('x')")!!, "recovered");
        expectError(state, "recovers('x') recovers(1)", luau::RUNTIME_ERROR, "stdin:1: luau_test::BAD_INPUT");
    };
}

fn String Sprite.toString(Sprite* self) => "a sprite";
fn double? spriteIndex(luau::State* state, Sprite* self, String name) {
    switch (name) {
        case "x": return self.x;
        case "y": return self.y;
        default: return state.fail("no field '%s'", name)~;
    }
}

fn int? readsBadIndexes(luau::State* state) {
    state.push(state.argOr(0, 5) ?? -1);
    state.push(state.argOr(-1, 6) ?? -1);
    state.push(state.argOr(9, 7) ?? -1);
    return 3;
}

fn void treats_indexes_out_of_range_as_missing() @test {
    @withState(; luau::State* state) {
        state.setFunction("readsBadIndexes", &readsBadIndexes)!!;
        test::eq(state.eval(String, "return table.concat({ readsBadIndexes(1, 2) }, ' ')")!!, "5 6 7");
    };
}

fn void supports_metamethods() @test {
    @withState(; luau::State* state) {
        Sprite sprite = { 1, 2 };
        state.setMethod(Sprite, "__tostring", &Sprite.toString)!!;
        state.setMethod(Sprite, "__index", &spriteIndex)!!;
        state.setGlobal("sprite", &sprite)!!;
        test::eq(state.eval(String, "return tostring(sprite)")!!, "a sprite");
        test::eq(state.eval(double, "return sprite.x + sprite.y")!!, 3.0);
        expectError(state, "print(sprite.z)", luau::RUNTIME_ERROR, "stdin:1: no field 'z'");
    };
}

fn void stops_a_required_module() @test {
    @withState(; luau::State* state) {
        int left = 1000;
        state.setStop(&stopAfter, &left);
        test::@error(state.run("pcall(require, './scripts/endless') require('./scripts/endless')"), luau::STOPPED);
        state.setStop(null);
        test::eq(state.eval(int, "return 1")!!, 1);
    };
}

fn int threadMain(void* result) {
    @pool_init(mem, 64 * 1024) {
        @withState(; luau::State* state) {
            state.setFunction("checked", &checked)!!;
            int total;
            for (int i = 0; i < 50; i++) {
                total += state.eval(int, "local n = 0 for i = 1, 1000 do n += i end if pcall(checked, -1) then return 0 end return n")!!;
            }
            *(int*)result = total;
        };
    };
    return 0;
}

fn void separate_states_run_on_separate_threads() @test {
    Thread[4] threads;
    int[4] results;
    foreach (i, &thread : threads) thread.create(&threadMain, &results[i])!!;
    foreach (&thread : threads) thread.join();
    foreach (result : results) test::eq(result, 500500 * 50);
}

fn void? refuses(luau::State* state) => luau::WRONG_TYPE~;

fn void names_a_fault_that_has_no_message() @test {
    @withState(; luau::State* state) {
        state.setFunction("refuses", &refuses)!!;
        expectError(state, "refuses()", luau::RUNTIME_ERROR, "stdin:1: luau::WRONG_TYPE");
    };
}

fn void a_stop_during_a_raw_call_does_not_stick() @test {
    @withState(; luau::State* state) {
        int left = 1000;
        state.setStop(&stopAfter, &left);
        String source = "while true do end";
        test::eq(raw::loadString(state.raw, source.ptr, (usz)source.len, "=raw"), (CInt)raw::Status.OK);
        test::eq(raw::pcall(state.raw, 0, 0, 0), (CInt)raw::Status.ERRRUN);
        raw::pop(state.raw, 1);
        left = int::max;
        test::eq(state.eval(int, "local n = 0 for i = 1, 100 do n += i end return n")!!, 5050);
    };
}

fn void set_calls_keep_the_sandbox_locked_without_memory() @test {
    for (sz limit = 100; limit < 3000; limit += 100) {
        LimitedAllocator allocator = { sz::max };
        luau::State state = luau::create(&allocator)!!;
        Sprite sprite;
        state.setMethod(Sprite, "getX", &Sprite.getX)!!;
        state.setGlobal("sprite", &sprite)!!;
        allocator.left = limit;
        for (int i = 0; i < 64; i++) {
            if (catch state.setGlobal(string::tformat("global%d", i), 1)) break;
            if (catch state.setMethod(Sprite, string::tformat("method%d", i), &Sprite.getX)) break;
        }
        allocator.left = sz::max;
        test::@error(state.run("_G.print = nil"), luau::RUNTIME_ERROR);
        test::@error(state.run("getmetatable(sprite).__index.getX = print"), luau::RUNTIME_ERROR);
        test::@error(state.run("getmetatable(sprite).__index = {}"), luau::RUNTIME_ERROR);
        state.free();
    }
}

int pings;

fn int answer() => 42;
fn void ping() => pings++;
fn int? answerOrFail() => pings > 100 ? BAD_INPUT~ : 43;
fn void? alwaysFails() => BAD_INPUT~;
fn String describe() => "no parameters";
fn Sprite origin() => { 0, 0 };

fn int? pushesNoParameterFunction(luau::State* state) {
    state.pushFunction("answer", &answer);
    return 1;
}

fn void exposes_functions_without_parameters() @test {
    @withState(; luau::State* state) {
        state.setFunction("answer", &answer)!!;
        state.setFunction("ping", &ping)!!;
        state.setFunction("answerOrFail", &answerOrFail)!!;
        state.setFunction("alwaysFails", &alwaysFails)!!;
        state.setFunction("describe", &describe)!!;
        state.setFunction("origin", &origin)!!;
        state.setFunction("pushesNoParameterFunction", &pushesNoParameterFunction)!!;
        state.setMethod(Sprite, "answer", &answer)!!;
        state.setMethod(Sprite, "getX", &Sprite.getX)!!;

        pings = 0;
        test::eq(state.eval(int, "return answer()")!!, 42);
        test::eq(state.eval(int, "return answer(1, 2, 3)")!!, 42);
        test::eq(state.eval(int, "ping() ping() return select('#', ping())")!!, 0);
        test::eq(pings, 3);
        test::eq(state.eval(int, "return answerOrFail()")!!, 43);
        test::eq(state.eval(String, "return describe()")!!, "no parameters");
        test::eq(state.eval(double, "return origin():getX()")!!, 0.0);
        test::eq(state.eval(int, "return origin().answer()")!!, 42);
        test::eq(state.eval(int, "return pushesNoParameterFunction()()")!!, 42);
        expectError(state, "alwaysFails()", luau::RUNTIME_ERROR, "stdin:1: luau_test::BAD_INPUT");
        pings = 101;
        expectError(state, "answerOrFail()", luau::RUNTIME_ERROR, "stdin:1: luau_test::BAD_INPUT");
    };
}
