@echo off
setlocal
set TARGET=windows-x64

for /f "usebackq delims=" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set VS=%%i
set "PATH=%PATH%;%VS%\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin"

cd /d "%~dp0.."
cmake -S native -B build\%TARGET% -A x64 || exit /b 1
cmake --build build\%TARGET% --config Release --target luau --parallel || exit /b 1
if not exist libs\%TARGET% mkdir libs\%TARGET%
copy /y build\%TARGET%\Release\luau.lib libs\%TARGET%\luau.lib || exit /b 1
