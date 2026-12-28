#include <WinSock2.h>
#include <Windows.h>
#include <algorithm>
#include <cstdint>
#include <map>

#include "skse/PluginAPI.h"
#include "skse/skse_version.h"
#include "skse/GameAPI.h"
#include "skse/GameData.h"
#include "skse/GameExtraData.h"
#include "skse/GameMenus.h"
#include "skse/GameObjects.h"
#include "skse/GameReferences.h"
#include "skse/GameRTTI.h"
#include "skse/GameThreads.h"

#include "bridge.h"
#include "text.h"

namespace {
constexpr UInt32 kGoldFormId = 0xF;
constexpr ULONGLONG kItemsMs = 2000;

Shared g_shared;
SKSETaskInterface* g_tasks = nullptr;
std::atomic<bool> g_pending{false};
std::atomic<bool> g_stop{false};
ULONGLONG g_itemsAt = 0;
SInt32 g_gold = 0;
double g_carried = 0;

const char* NameOf(TESForm* form) {
    TESFullName* full = form == nullptr ? nullptr : DYNAMIC_CAST(form, TESForm, TESFullName);
    return full == nullptr ? nullptr : full->name.data;
}

bool HasText(const char* text) { return text != nullptr && *text != 0; }

const char* PlaceName(TESObjectCELL* cell) {
    if (HasText(cell->fullName.name.data)) return cell->fullName.name.data;
    TESForm* world = reinterpret_cast<TESForm*>(cell->unk84);
    return world != nullptr && world->formType == kFormType_WorldSpace ? NameOf(world) : nullptr;
}

ExtraContainerChanges::Data* Changes(PlayerCharacter* player) {
    auto* extra = static_cast<ExtraContainerChanges*>(player->extraData.GetByType(kExtraData_ContainerChanges));
    return extra == nullptr ? nullptr : extra->data;
}

struct Item {
    SInt32 count = 0;
    InventoryEntryData* entry = nullptr;
};

// The base container and the recorded changes together, as SKSE's own container functions do it.
std::map<TESForm*, Item> Items(PlayerCharacter* player) {
    std::map<TESForm*, Item> items;
    TESContainer* container = DYNAMIC_CAST(player->baseForm, TESForm, TESContainer);
    if (container != nullptr) {
        for (UInt32 i = 0; i < container->numEntries; ++i) {
            const TESContainer::Entry* entry = container->entries[i];
            if (entry != nullptr && entry->form != nullptr && entry->form->formType != kFormType_LeveledItem)
                items[entry->form].count += static_cast<SInt32>(entry->count);
        }
    }
    ExtraContainerChanges::Data* changes = Changes(player);
    if (changes != nullptr && changes->objList != nullptr) {
        for (auto it = changes->objList->Begin(); !it.End(); ++it) {
            InventoryEntryData* entry = it.Get();
            if (entry == nullptr || entry->type == nullptr || entry->type->formType == kFormType_LeveledItem) continue;
            Item& item = items[entry->type];
            item.count += entry->countDelta;
            item.entry = entry;
        }
    }
    return items;
}

struct Marks {
    bool right = false, left = false, favorite = false;
};

Marks MarksOf(const InventoryEntryData* entry) {
    Marks marks;
    if (entry == nullptr || entry->extendDataList == nullptr) return marks;
    for (auto it = entry->extendDataList->Begin(); !it.End(); ++it) {
        const BaseExtraList* extra = it.Get();
        if (extra == nullptr) continue;
        marks.right |= extra->HasType(kExtraData_Worn);
        marks.left |= extra->HasType(kExtraData_WornLeft);
        marks.favorite |= extra->HasType(kExtraData_Hotkey);
    }
    return marks;
}

const char* CategoryOf(TESForm* form) {
    switch (form->formType) {
        case kFormType_Weapon: return "Weapon";
        case kFormType_Armor: return "Apparel";
        case kFormType_Ammo: return "Ammo";
        case kFormType_Book: return "Book";
        case kFormType_Potion: return static_cast<AlchemyItem*>(form)->IsFood() ? "Food" : "Potion";
        case kFormType_Ingredient: return "Ingredient";
        case kFormType_ScrollItem: return "Scroll";
        case kFormType_Key: return "Key";
        case kFormType_SoulGem: return "SoulGem";
        case kFormType_Misc: return "Misc";
        default: return nullptr;
    }
}

std::string ItemsJson(PlayerCharacter* player, const std::map<TESForm*, Item>& items) {
    std::string out = "[";
    for (const auto& [form, item] : items) {
        const char* category = CategoryOf(form);
        if (item.count <= 0 || category == nullptr || form->formID == kGoldFormId || !form->IsPlayable()) continue;
        const char* name = item.entry != nullptr ? CALL_MEMBER_FN(item.entry, GenerateName)() : NameOf(form);
        if (!HasText(name)) continue;
        const Marks marks = MarksOf(item.entry);
        TESValueForm* value = DYNAMIC_CAST(form, TESForm, TESValueForm);
        const SInt32 worth = item.entry != nullptr ? CALL_MEMBER_FN(item.entry, GetValue)()
                                                   : value != nullptr ? static_cast<SInt32>(value->value) : 0;
        char id[16];
        std::snprintf(id, sizeof(id), "0x%08lX", form->formID);
        if (out.size() > 1) out += ',';
        out += "{\"f\":\"" + std::string(id) + "\",\"n\":" + Text::Quote(name) + ",\"t\":\"" + category
                + "\",\"c\":" + std::to_string(item.count) + ",\"w\":" + Text::Number(GetFormWeight(form))
                + ",\"v\":" + std::to_string(worth) + ",\"e\":" + std::to_string((marks.right ? 1 : 0) + (marks.left ? 2 : 0))
                + ",\"h\":" + (marks.favorite ? "1" : "0");
        if (form->formType == kFormType_Weapon)
            out += ",\"k\":" + std::to_string(static_cast<TESObjectWEAP*>(form)->gameData.type);
        if (form->formType == kFormType_Armor)
            out += ",\"k\":" + std::to_string(static_cast<TESObjectARMO*>(form)->bipedObject.data.weightClass);
        if (item.entry != nullptr && (form->formType == kFormType_Weapon || form->formType == kFormType_Ammo))
            out += ",\"d\":" + Text::Number(CALL_MEMBER_FN(player, GetDamage)(item.entry));
        if (item.entry != nullptr && form->formType == kFormType_Armor)
            out += ",\"d\":" + Text::Number(CALL_MEMBER_FN(player, GetArmorValue)(item.entry));
        out += '}';
    }
    return out + ']';
}

bool MenuOpen(MenuManager* menus, BSFixedString& name) { return menus->IsMenuOpen(&name); }

void CountPack(const std::map<TESForm*, Item>& items) {
    g_gold = 0;
    g_carried = 0;
    for (const auto& [form, item] : items) {
        if (item.count <= 0) continue;
        if (form->formID == kGoldFormId) g_gold = item.count;
        g_carried += GetFormWeight(form) * item.count;
    }
}

std::string StatsJson(PlayerCharacter* player, bool inGame) {
    MenuManager* menus = MenuManager::GetSingleton();
    UIStringHolder* names = UIStringHolder::GetSingleton();
    bool mainMenu = false, loading = false, dialogue = false, paused = false;
    if (menus != nullptr && names != nullptr) {
        mainMenu = MenuOpen(menus, names->mainMenu);
        loading = MenuOpen(menus, names->loadingMenu);
        dialogue = MenuOpen(menus, names->dialogueMenu);
        BSFixedString* pausing[] = {&names->inventoryMenu, &names->console, &names->messageBoxMenu, &names->magicMenu,
                                    &names->tweenMenu, &names->barterMenu, &names->giftMenu, &names->mapMenu,
                                    &names->lockpickingMenu, &names->statsMenu, &names->containerMenu, &names->sleepWaitMenu,
                                    &names->levelUpMenu, &names->journalMenu, &names->bookMenu, &names->favoritesMenu,
                                    &names->raceSexMenu, &names->craftingMenu, &names->trainingMenu};
        for (BSFixedString* name : pausing) paused = paused || MenuOpen(menus, *name);
    }
    const auto flag = [](const char* name, bool value) {
        return std::string(",\"") + name + "\":" + (value ? "1" : "0");
    };
    std::string out = std::string("{\"game\":") + (inGame && !mainMenu ? "1" : "0") + flag("menu", mainMenu)
            + flag("load", loading) + flag("talk", dialogue) + flag("pause", paused);
    if (!inGame || mainMenu) return out + '}';

    static const UInt32 health = LookupActorValueByName("Health");
    static const UInt32 magicka = LookupActorValueByName("Magicka");
    static const UInt32 stamina = LookupActorValueByName("Stamina");
    static const UInt32 carry = LookupActorValueByName("CarryWeight");
    ActorValueOwner& values = player->actorValueOwner;
    const auto pair = [&](const char* name, UInt32 id) {
        return std::string(",\"") + name + "\":[" + Text::Number(values.GetCurrent(id)) + ','
                + Text::Number(values.GetMaximum(id)) + ']';
    };
    return out + flag("fight", player->IsInCombat()) + ",\"name\":" + Text::Quote(NameOf(player->baseForm))
            + ",\"place\":" + Text::Quote(PlaceName(player->parentCell))
            + ",\"level\":" + std::to_string(CALL_MEMBER_FN(player, GetLevel)()) + pair("health", health)
            + pair("magicka", magicka) + pair("stamina", stamina) + ",\"gold\":" + std::to_string(g_gold)
            + ",\"carried\":" + Text::Number(g_carried) + ",\"carry\":" + Text::Number(values.GetCurrent(carry)) + '}';
}

void Apply(PlayerCharacter* player, const Command& command, const std::map<TESForm*, Item>& items) {
    TESForm* form = LookupFormByID(command.formId);
    const auto found = items.find(form);
    EquipManager* equip = EquipManager::GetSingleton();
    if (form == nullptr || equip == nullptr || found == items.end() || found->second.count <= 0) return;
    if (form->formType != kFormType_Weapon && form->formType != kFormType_Armor && form->formType != kFormType_Ammo) return;
    const SInt32 count = form->IsAmmo() ? found->second.count : 1;
    BaseExtraList *right = nullptr, *left = nullptr, *first = nullptr;
    const InventoryEntryData* entry = found->second.entry;
    if (entry != nullptr && entry->extendDataList != nullptr) {
        entry->GetExtraWornBaseLists(&right, &left);
        first = entry->extendDataList->GetNthItem(0);
    }
    const auto unequip = [&](BaseExtraList* worn, BGSEquipSlot* slot) {
        CALL_MEMBER_FN(equip, UnequipItem)(player, form, worn, count, slot, true, false, true, false, nullptr);
    };
    if (command.kind == Command::Unequip) {
        if (right != nullptr && command.hand != 2) unequip(right, GetRightHandSlot());
        if (left != nullptr && command.hand != 1) unequip(left, GetLeftHandSlot());
        return;
    }
    if (right != nullptr || left != nullptr) {
        const bool otherHandFree = command.hand == 1 ? right == nullptr : command.hand == 2 && left == nullptr;
        if (form->formType != kFormType_Weapon || !otherHandFree || found->second.count < 2) return;
        first = nullptr;
    }
    BGSEquipSlot* slot = form->formType != kFormType_Weapon ? nullptr
            : command.hand == 1 ? GetRightHandSlot() : command.hand == 2 ? GetLeftHandSlot() : nullptr;
    CALL_MEMBER_FN(equip, EquipItem)(player, form, first, count, slot, true, false, false, nullptr);
}

class Refresh : public TaskDelegate {
public:
    void Run() override {
        PlayerCharacter* player = *g_thePlayer;
        const bool inGame = player != nullptr && player->baseForm != nullptr && player->parentCell != nullptr;
        std::vector<Command> commands;
        {
            std::lock_guard<std::mutex> hold(g_shared.lock);
            commands.swap(g_shared.commands);
        }
        const ULONGLONG now = GetTickCount64();
        const bool itemsDue = !commands.empty() || now - g_itemsAt >= kItemsMs;
        std::string list;
        if (itemsDue) {
            // The port interprets plugins, so the pack is walked only when its list is due.
            std::map<TESForm*, Item> items;
            if (inGame) items = Items(player);
            for (const Command& command : commands) Apply(player, command, items);
            if (inGame && !commands.empty()) items = Items(player);
            CountPack(items);
            list = ItemsJson(player, items);
            g_itemsAt = now;
        }
        std::string stats = StatsJson(player, inGame);
        std::lock_guard<std::mutex> hold(g_shared.lock);
        g_shared.stats.swap(stats);
        if (itemsDue) g_shared.items.swap(list);
    }

    void Dispose() override { g_pending = false; }
};

Refresh g_refresh;

DWORD WINAPI Worker(LPVOID) {
    Bridge::Run(g_shared, [] {
        if (!g_pending.exchange(true)) g_tasks->AddTask(&g_refresh);
    }, g_stop);
    return 0;
}

void OnMessage(SKSEMessagingInterface::Message* message) {
    if (message->type != SKSEMessagingInterface::kMessage_DataLoaded) return;
    const HANDLE thread = CreateThread(nullptr, 0, Worker, nullptr, 0, nullptr);
    if (thread != nullptr) CloseHandle(thread);
}
}  // namespace

extern "C" {
__declspec(dllexport) bool SKSEPlugin_Query(const SKSEInterface* skse, PluginInfo* info) {
    info->infoVersion = PluginInfo::kInfoVersion;
    info->name = "SkyrimDS";
    info->version = 1;
    return !skse->isEditor && skse->runtimeVersion == RUNTIME_VERSION_1_9_32_0;
}

__declspec(dllexport) bool SKSEPlugin_Load(const SKSEInterface* skse) {
    g_tasks = static_cast<SKSETaskInterface*>(skse->QueryInterface(kInterface_Task));
    auto* messages = static_cast<SKSEMessagingInterface*>(skse->QueryInterface(kInterface_Messaging));
    return g_tasks != nullptr && messages != nullptr
            && messages->RegisterListener(skse->GetPluginHandle(), "SKSE", OnMessage);
}
}
