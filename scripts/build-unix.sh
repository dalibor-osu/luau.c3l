#!/bin/sh
set -e
cd "$(dirname "$0")/.."

case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) target=linux-x64 ;;
    *) echo "Unsupported system: $(uname -s) $(uname -m)" >&2; exit 1 ;;
esac

out="build/$target"
rm -rf "$out"
mkdir -p "$out" "libs/$target"

includes="-I luau/Require/include -I luau/CLI/include"
for part in Common Ast Bytecode Compiler Config VM; do
    includes="$includes -I luau/$part/include"
done

{
    for part in Common Ast Bytecode Compiler Config VM Require; do
        find "luau/$part/src" -name '*.cpp'
    done
    echo luau/CLI/src/FileUtils.cpp
    echo luau/CLI/src/VfsNavigator.cpp
    echo native/luauc3.cpp
} | xargs -P "$(nproc)" -I {} sh -c '
    source=$1
    shift
    "$@" -c "$source" -o "'"$out"'/$(echo "$source" | tr / _).o"
' sh {} ${CXX:-c++} -std=c++17 -O2 -DNDEBUG -fPIC -fno-math-errno \
    -DLUA_USE_LONGJMP=1 '-DLUA_API=extern "C"' '-DLUACODE_API=extern "C"' $includes

rm -f "libs/$target/libluau.a"
ar rcs "libs/$target/libluau.a" "$out"/*.o
