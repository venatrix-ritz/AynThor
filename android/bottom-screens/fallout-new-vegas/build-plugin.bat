@echo off
rem build-plugin.bat FNVDS_DIR NVSE_DIR OUT_DIR
rem Statically linked: the port offers KERNEL32 and USER32, not Microsoft's C++ runtime DLLs in full.
call "%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsamd64_x86.bat" >nul 2>nul
if not exist "%~3" mkdir "%~3"
cl /nologo /c /O2 /MT /EHsc /std:c++20 /utf-8 /DNDEBUG /DRUNTIME /DRUNTIME_VERSION=0x040020D0 /FI nvse/prefix.h /I "%~2" /I "%~2\nvse" /I "%~2\nvse\nvse" /Fo"%~3\plugin.obj" "%~1\native\plugin.cpp" || exit /b 1
link /nologo /DLL /MACHINE:X86 /OPT:REF /OPT:ICF /SAFESEH:NO /OUT:"%~3\FNVDS.dll" "%~3\plugin.obj" kernel32.lib user32.lib
