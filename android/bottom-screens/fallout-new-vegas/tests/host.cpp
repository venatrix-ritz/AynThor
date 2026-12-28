#include <windows.h>
#include <cstdio>
#include "nvse/PluginAPI.h"
static bool __cdecl Listen(PluginHandle, const char*, NVSEMessagingInterface::EventCallback) { return true; }
static NVSEMessagingInterface g_messaging{};
static NVSEConsoleInterface g_console{};
static NVSEScriptInterface g_script{};
static void* __cdecl Query(UInt32 id) {
    if (id == kInterface_Messaging) return &g_messaging;
    if (id == kInterface_Console) return &g_console;
    return id == kInterface_Script ? &g_script : nullptr;
}
static PluginHandle __cdecl Handle() { return 1; }
int main(int argc, char** argv) {
    HMODULE dll = LoadLibraryA(argv[1]);
    if (!dll) { printf("load failed %lu\n", GetLastError()); return 1; }
    g_messaging.RegisterListener = Listen;
    NVSEInterface nvse{};
    nvse.runtimeVersion = 0x040020D0;
    nvse.QueryInterface = Query;
    nvse.GetPluginHandle = Handle;
    PluginInfo info{};
    auto query = (bool (*)(const NVSEInterface*, PluginInfo*))GetProcAddress(dll, "NVSEPlugin_Query");
    auto load = (bool (*)(NVSEInterface*))GetProcAddress(dll, "NVSEPlugin_Load");
    printf("query=%d load=%d name=%s\n", query(&nvse, &info), load(&nvse), info.name);
    fflush(stdout);
    Sleep(atoi(argv[2]) * 1000);
    printf("host done\n");
    TerminateProcess(GetCurrentProcess(), 0);
}
