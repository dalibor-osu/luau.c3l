# luau.c3l

Unofficial [C3](https://c3-lang.org/) bindings for [Luau](https://github.com/luau-lang/luau), a scripting language with types, based on Lua 5.1.

All the language code is the work of others:

- [Luau](https://github.com/luau-lang/luau) by Roblox Corporation and contributors
- [Lua](https://www.lua.org/) by Lua.org, PUC-Rio, the language that Luau is based on

This project only adds the C3 bindings and the builds. It is not affiliated with the original authors.

## Install

1. Download `luau.c3l` from the [releases](https://github.com/dalibor-osu/luau.c3l/releases) and put it in the library folder of your project, for example `lib`.
2. Add it to `project.json`:

```json
"dependency-search-paths": ["lib"],
"dependencies": ["luau"]
```

A clone of this repository doesn't contain the native libraries. If you use a clone, build them first (see [Build](#build)).

Made for C3 0.8.7.

## Usage

```c3
import luau;
import std::io;

struct Ball {
    double x;
    double y;
}

fn void Ball.move(Ball* self, double x, double y) {
    self.x += x;
    self.y += y;
}

fn double add(double a, double b) => a + b;

fn int main() {
    luau::State state = luau::create()!!;
    defer state.free();

    Ball ball;
    state.setFunction("add", &add)!!;
    state.setMethod(Ball, "move", &Ball.move)!!;
    state.setGlobal("ball", &ball)!!;

    if (catch reason = state.run("ball:move(add(1, 2), 5)")) {
        io::printfn("%s: %s", reason, state.getError());
        return 1;
    }
    io::printfn("%s, %s", ball.x, ball.y);
    return 0;
}
```

| Function | What it does |
|---|---|
| `run`, `runFile` | Runs a script |
| `eval`, `evalFile` | Runs a script and returns its first result as the type you pass |
| `call` | Calls a script function that you got as `luau::Function` |
| `setGlobal`, `setFunction`, `setMethod` | Gives scripts a value, a function or a method of a struct |
| `setStop` | Sets a function that can stop the script |
| `getError`, `getTraceback` | Text of the last error |

- Set globals, functions and methods before you run the scripts that use them. Globals that a script creates are not visible to other scripts.
- A script that fails returns `luau::COMPILE_ERROR`, `luau::RUNTIME_ERROR`, `luau::STOPPED`, `luau::FILE_ERROR` or `mem::OUT_OF_MEMORY`. A result of another type than you asked for is `luau::WRONG_TYPE`. You can keep using the state after any of them.
- A `String` result is allocated with the temp allocator. Free a `luau::Function` with `release`.
- `run` and `eval` can take the text of a file that is open in an editor. Pass `"@path/to/script.luau"` as the second argument, so that `require` looks for modules next to that file. The file has to exist.
- The C functions are in `luau::raw`, for example `raw::pushnumber` for `lua_pushnumber` (see [Raw functions](#raw-functions)).

See [example](example/src/main.c3) for script files, error messages and a time limit. After building the library, run it with `c3c run` in the `example` folder.

### Types

| C3 | Luau |
|---|---|
| `bool` | `boolean` |
| Integers and floats | `number` |
| `String` | `string` |
| `float[<3>]` | `vector` |
| `luau::Function` | `function` |
| Pointer to a struct | The object itself, or `nil` for `null` |
| Struct | A copy of the object |

If you pass a pointer, keep the object alive and in the same place while scripts can use it. Items of a `List` move when it grows. Luau frees the copies on its own, but nothing that they point to. A pointer to a copy is valid only until your function returns. One state can use up to 127 struct types.

### Functions

`setFunction` and `setMethod` convert the arguments and the result of an ordinary C3 function. If it returns a fault, the script gets an error.

Add a `luau::State*` parameter to use the state. Scripts don't see it. With it you can also write your own error message:

```c3
fn Ball*? spawn(luau::State* state, double x) {
    if (x < 0) return state.fail("x must be positive, got %s", x)~;
    ...
}
```

For optional arguments, tables or more results, use a function that takes only the state and returns the number of results:

```c3
fn int? spawn(luau::State* state) {
    String name = state.arg(String, 1)!;
    double x = state.argOr(2, 0.0)!;
    int size = state.argFieldOr(3, "size", 10)!;
    state.push(name);
    state.push(x + size);
    return 2;
}
```

A method with a name like `__add` or `__tostring` is a metamethod. If you set `__index`, scripts can't call the other methods with `ball:move()` unless your function returns them.

### Stopping a script

```c3
fn bool isLate(void* deadline) => clock::now() > *(Clock*)deadline;

Clock deadline = clock::now() + time::sec(2);
state.setStop(&isLate, &deadline);
```

Luau calls the function in every loop iteration and function call, so keep it fast. Scripts can't catch the stop with `pcall`. It doesn't work inside one long call of a built-in function, for example `string.find` with a slow pattern.

### Differences from the luau tool

Scripts run the same way as in the official `luau` command line tool, with the same globals and `require`. The library also turns on the same new language features, for the whole process. It has no native code generation (`--codegen`), profiler or interactive prompt.

`require` can load Luau files from anywhere on the disk, as in the tool. Keep that in mind when you run scripts from other people.

### Raw functions

| C | C3 |
|---|---|
| `lua_pushnumber`, `luau_load` | `raw::pushnumber`, `raw::load` |
| `luaL_checknumber`, `luaopen_math` | `rawlib::checknumber`, `rawlib::openmath` |
| `luarequire_registermodule` | `rawrequire::registermodule` |

Pass them `state.raw`. `lua_break` is `raw::breakthread`, because `break` is a keyword in C3, and `lua_pushvfstring` is missing.

Many of them can raise a Luau error. It skips the `defer` statements of your function, and it ends the process if no script or `raw::pcall` is running. The other functions of this library don't do that, unless memory runs out while your function reads arguments or pushes results.

### Threads

Use a state on one thread at a time. Different states can run on different threads. If that isn't the main thread, wrap the calls in `@pool_init(mem, 64 * 1024) { ... };`, because C3 creates the temp allocator only for the main thread.

## Platforms

| Target | Status |
|---|---|
| windows-x64 | Tested |
| linux-x64 | Tested in WSL, with programs compiled by c3c on Windows |

More details about the language are in the [Luau documentation](https://luau.org/).

## Build

```
git clone --recurse-submodules --shallow-submodules https://github.com/dalibor-osu/luau.c3l.git
```

- **Windows:** `scripts\build-windows.bat`. Needs Visual Studio with C++ and CMake.
- **Linux:** `sh scripts/build-unix.sh`. Needs a C++17 compiler.

The result goes to `libs`. To test it, run `c3c test` in the `test` folder.

## Versions

A release is named after the Luau version it contains, plus the release number of these bindings. `v0.751-2` is the second release for Luau 0.751.

## AI Disclaimer

The code was generated by Claude Code and tested manually on Windows + on Linux using WSL.

## License

The bindings are under the [MIT license](LICENSE). Luau is under [its own MIT license](LICENSE-luau) and contains code from Lua, which is under [its MIT license](LICENSE-lua).
