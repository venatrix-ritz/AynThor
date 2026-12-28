@echo off
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvarsamd64_x86.bat" >nul
rem build.bat SKSE_SRC OUT_DIR   (SKSE_SRC = src folder of skse_1_07_03)
set S=%~dp0..
set K=%~1
set O=%~2
set F=/nologo /c /MP /O2 /MT /EHsc /std:c++20 /Zc:strictStrings- /permissive /utf-8 /W0 /DNDEBUG /DWIN32 /D_WINDOWS /D_USRDLL /DNOMINMAX /D_CRT_SECURE_NO_WARNINGS /DRUNTIME /DRUNTIME_VERSION=0x09200000 /I %K% /I %K%\skse
if not exist %O%\plugin mkdir %O%\plugin
cl %F% /FI %S%\plugin\prefix.h /Fo%O%\plugin\ %S%\plugin\plugin.cpp %K%\skse\skse\GameAPI.cpp %K%\skse\skse\GameBSExtraData.cpp %K%\skse\skse\GameData.cpp %K%\skse\skse\GameExtraData.cpp %K%\skse\skse\GameForms.cpp %K%\skse\skse\GameFormComponents.cpp %K%\skse\skse\GameMenus.cpp %K%\skse\skse\GameObjects.cpp %K%\skse\skse\GameReferences.cpp %K%\skse\skse\GameRTTI.cpp %K%\skse\skse\GameTypes.cpp %K%\skse\skse\Utilities.cpp %K%\skse\skse\HashUtil.cpp %K%\common\IErrors.cpp %S%\plugin\log.cpp %K%\skse\skse\ScaleformAPI.cpp || exit /b 1
link /nologo /DLL /MACHINE:X86 /OPT:REF /OPT:ICF /SAFESEH:NO /OUT:%O%\SkyrimDS.dll %O%\plugin\*.obj kernel32.lib user32.lib || exit /b 1
