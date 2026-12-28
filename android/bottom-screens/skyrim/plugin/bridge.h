#pragma once
#include <WinSock2.h>
#include <Windows.h>
#include <algorithm>
#include <cstdint>
#include <string>
#include <type_traits>
#include "link.h"
#include <atomic>
#include <mutex>
#include <string>
#include <vector>

struct Command {
    enum Kind { Equip, Unequip } kind;
    unsigned long formId;
    int hand;  // 0 the game's choice, 1 right, 2 left
};

// Filled on the game's main thread, sent by the link thread. Neither holds the lock while calling the game.
struct Shared {
    std::mutex lock;
    std::string stats;
    std::string items;
    std::vector<Command> commands;
};

namespace Bridge {
constexpr unsigned short kPort = 47889;
constexpr ULONGLONG kStatsMs = 250;

inline bool Parse(const std::string& line, Command& command) {
    char name[16]{};
    unsigned long formId = 0;
    int hand = 0;
    char rest = 0;
    if (std::sscanf(line.c_str(), "%15s %lx %d %c", name, &formId, &hand, &rest) != 3) return false;
    if (formId == 0 || hand < 0 || hand > 2) return false;
    const std::string kind(name);
    if (kind != "EQUIP" && kind != "UNEQUIP") return false;
    command = {kind == "EQUIP" ? Command::Equip : Command::Unequip, formId, hand};
    return true;
}

inline bool SendIfNew(Link::Channel& channel, char kind, const std::string& next, std::string& sent) {
    if (next.empty() || next == sent) return true;
    const std::string line = std::string(1, kind) + ' ' + next + '\n';
    if (!channel.Send(line.data(), line.size())) return false;
    sent = next;
    return true;
}

// refresh() asks the game for new data and must return at once.
template <class Refresh>
void Run(Shared& shared, Refresh refresh, const std::atomic<bool>& stop) {
    Link::Winsock winsock{};
    winsock.Load();
    while (!stop) {
        Link::Channel channel(winsock);
        if (!channel.Open(kPort)) {
            Sleep(1000);
            continue;
        }
        const std::string hello = "HELLO SKYRIMDS/1\n";
        if (!channel.Send(hello.data(), hello.size())) continue;
        std::string sentStats, sentItems, incoming;
        ULONGLONG askedAt = 0;
        while (!stop) {
            const ULONGLONG now = GetTickCount64();
            if (now - askedAt >= kStatsMs) {
                refresh();
                askedAt = now;
            }
            std::string stats, items;
            {
                std::lock_guard<std::mutex> hold(shared.lock);
                stats = shared.stats;
                items = shared.items;
            }
            if (!SendIfNew(channel, 'S', stats, sentStats) || !SendIfNew(channel, 'I', items, sentItems)) break;
            char data[256];
            const int received = channel.Receive(data, sizeof(data), 50);
            if (received < 0) break;
            incoming.append(data, static_cast<size_t>(received));
            for (size_t end; (end = incoming.find('\n')) != std::string::npos; incoming.erase(0, end + 1)) {
                Command command{};
                if (!Parse(incoming.substr(0, end), command)) continue;
                std::lock_guard<std::mutex> hold(shared.lock);
                if (shared.commands.size() < 16) shared.commands.push_back(command);
            }
            if (incoming.size() > 4096) incoming.clear();
        }
    }
}
}  // namespace Bridge
