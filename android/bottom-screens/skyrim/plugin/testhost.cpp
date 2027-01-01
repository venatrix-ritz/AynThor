// Drives the plugin's link with made-up data: testhost.exe <seconds>. Equip commands change the fake inventory.
#include "bridge.h"
#include <cstdio>
#include <cstdlib>
#include <thread>

int main(int count, char** arguments) {
    Shared shared;
    std::atomic<bool> stop{false};
    int equipped = 1, health = 100;
    const auto refresh = [&] {
        std::lock_guard<std::mutex> hold(shared.lock);
        for (const Command& command : shared.commands) {
            std::printf("COMMAND %d %08lx %d\n", command.kind, command.formId, command.hand);
            std::fflush(stdout);
            if (command.formId == 0x12EB7) equipped = command.kind == Command::Equip ? (command.hand == 2 ? 2 : 1) : 0;
        }
        shared.commands.clear();
        health = health > 20 ? health - 1 : 100;
        shared.stats = "{\"game\":1,\"menu\":0,\"load\":0,\"talk\":0,\"pause\":0,\"fight\":0,\"name\":\"Test Hero\","
                "\"place\":\"Whiterun\",\"level\":12,\"health\":[" + std::to_string(health) + ".0,150.0],"
                "\"magicka\":[80.0,100.0],\"stamina\":[110.0,120.0],\"gold\":1234,\"carried\":187.5,\"carry\":320.0}";
        std::string items = "[{\"f\":\"0x00012EB7\",\"n\":\"Iron Sword (Fine)\",\"t\":\"Weapon\",\"c\":2,\"w\":9.0,\"v\":35,"
                "\"e\":" + std::to_string(equipped) + ",\"h\":1,\"k\":1,\"d\":11.0}"
                ",{\"f\":\"0x0003B562\",\"n\":\"Long Bow\",\"t\":\"Weapon\",\"c\":1,\"w\":5.0,\"v\":30,\"e\":0,\"h\":0,\"k\":7,\"d\":9.0}"
                ",{\"f\":\"0x0001397D\",\"n\":\"Iron Arrow\",\"t\":\"Ammo\",\"c\":57,\"w\":0.0,\"v\":1,\"e\":1,\"h\":0,\"d\":8.0}"
                ",{\"f\":\"0x00012E49\",\"n\":\"Iron Armor\",\"t\":\"Apparel\",\"c\":1,\"w\":30.0,\"v\":125,\"e\":1,\"h\":0,\"k\":1,\"d\":28.0}"
                ",{\"f\":\"0x0003EADE\",\"n\":\"Potion of Minor Healing\",\"t\":\"Potion\",\"c\":6,\"w\":0.5,\"v\":17,\"e\":0,\"h\":1}"
                ",{\"f\":\"0x00064B3F\",\"n\":\"Bread\",\"t\":\"Food\",\"c\":3,\"w\":0.2,\"v\":2,\"e\":0,\"h\":0}"
                ",{\"f\":\"0x0002E4E2\",\"n\":\"Petty Soul Gem\",\"t\":\"SoulGem\",\"c\":2,\"w\":0.1,\"v\":10,\"e\":0,\"h\":0}";
        for (int i = 0; i < 400; ++i) {
            char line[160];
            std::snprintf(line, sizeof(line), ",{\"f\":\"0x%08X\",\"n\":\"Test Book %03d\",\"t\":\"Book\",\"c\":1,\"w\":1.0,\"v\":5,\"e\":0,\"h\":0}",
                          0x100000 + i, i);
            items += line;
        }
        shared.items = items + "]";
    };
    std::thread worker([&] { Bridge::Run(shared, refresh, stop); });
    Sleep(1000 * (count > 1 ? std::atoi(arguments[1]) : 20));
    stop = true;
    worker.join();
}
