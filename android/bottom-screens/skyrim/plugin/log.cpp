// Stands in for SKSE's common/IDebugLog.cpp, which would add shell32 to the imports. Nothing is logged.
#include "common/IDebugLog.h"

void IDebugLog::Log(LogLevel, const char*, va_list) {}
void IDebugLog::Message(const char*, const char*) {}
void IDebugLog::Indent() {}
void IDebugLog::Outdent() {}
