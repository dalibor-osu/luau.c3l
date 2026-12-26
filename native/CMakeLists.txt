cmake_minimum_required(VERSION 3.15)
project(LuauC3 LANGUAGES CXX)

set(LUAU_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LUAU_STATIC_CRT OFF CACHE BOOL "" FORCE)
set(LUAU_EXTERN_C ON CACHE BOOL "" FORCE)

add_subdirectory(../luau luau EXCLUDE_FROM_ALL)

add_library(luau STATIC
    luauc3.cpp
    $<TARGET_OBJECTS:Luau.Common>
    $<TARGET_OBJECTS:Luau.Ast>
    $<TARGET_OBJECTS:Luau.Bytecode>
    $<TARGET_OBJECTS:Luau.Compiler>
    $<TARGET_OBJECTS:Luau.Config>
    $<TARGET_OBJECTS:Luau.VM>
    $<TARGET_OBJECTS:Luau.Require>
    $<TARGET_OBJECTS:Luau.CLI.lib>
)
target_link_libraries(luau PRIVATE Luau.Common Luau.Compiler Luau.VM Luau.Require Luau.CLI.lib)
