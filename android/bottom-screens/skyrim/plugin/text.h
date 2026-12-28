#pragma once
#include <cstdio>
#include <string>

namespace Text {
inline bool IsUtf8(const char* text) {
    for (const unsigned char* at = reinterpret_cast<const unsigned char*>(text); *at != 0;) {
        const int more = *at < 0x80 ? 0 : (*at & 0xE0) == 0xC0 ? 1 : (*at & 0xF0) == 0xE0 ? 2 : (*at & 0xF8) == 0xF0 ? 3 : -1;
        if (more < 0) return false;
        ++at;
        for (int i = 0; i < more; ++i, ++at)
            if ((*at & 0xC0) != 0x80) return false;
    }
    return true;
}

// Older string tables are not UTF-8; their bytes are taken as Latin-1.
inline std::string Quote(const char* text) {
    std::string out = "\"";
    if (text != nullptr) {
        const bool utf8 = IsUtf8(text);
        for (const char* at = text; *at != 0; ++at) {
            const unsigned char value = static_cast<unsigned char>(*at);
            if (value == '"' || value == '\\') {
                out += '\\';
                out += *at;
            } else if (value < 0x20) {
                out += ' ';
            } else if (value >= 0x80 && !utf8) {
                out += static_cast<char>(0xC0 | (value >> 6));
                out += static_cast<char>(0x80 | (value & 0x3F));
            } else {
                out += *at;
            }
        }
    }
    return out + '"';
}

inline std::string Number(double value) {
    char text[48];
    if (!(value > -1e9 && value < 1e9)) return "0";
    std::snprintf(text, sizeof(text), "%.1f", value);
    return text;
}
}  // namespace Text
