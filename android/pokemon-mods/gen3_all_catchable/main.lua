return function(mod)
  local Encounters = require("src.core.game3.encounters")
  local Evolution = require("src.core.game3.evolution")
  local Dex = require("src.core.game3.dex")
  local Runtime = require("src.core.game3.runtime")
  local Flags = require("src.core.game3.scripting.flags")
  local Space = require("src.core.game3.scripting.space")
  local Area = require("src.ui.game3.rse.pokedex_area")
  local Game3 = require("src.core.Game3")

  local version = require("src.core.GameVersion").get()
  local placements = assert(load(mod:read("placements.lua"), "@placements", "t", {}))()[version]
  local loadFromMod, findMapsWithMon, reset = Encounters.loadFromMod, Area.findMapsWithMon, Game3.reset
  local changed, legendaries = {}, {}

  local function put(slot, species, level)
    local old = changed[slot]
    slot.species = species
    slot.minLevel, slot.maxLevel = level or old.minLevel, level or old.maxLevel
  end

  local function restore()
    for slot, old in pairs(changed) do put(slot, old.species) end
    changed, legendaries = {}, {}
  end

  -- One map is stored under several names, each with its own copy of the table.
  local function apply()
    restore()
    local copies = {}
    for _, entry in pairs(Encounters._tables) do
      if type(entry) == "table" and entry.mapGroup then
        local key = entry.mapGroup .. ":" .. entry.mapNum
        copies[key] = copies[key] or {}
        table.insert(copies[key], entry)
      end
    end
    for _, row in ipairs(placements) do
      local key, area, index, was, species, level = unpack(row)
      for _, entry in ipairs(copies[key] or {}) do
        local slot = entry[area] and entry[area].slots[index]
        if slot and slot.species == was then
          changed[slot] = { species = was, minLevel = slot.minLevel, maxLevel = slot.maxLevel }
          if level then
            legendaries[#legendaries + 1] = { slot = slot, species = species, level = level }
          else
            put(slot, species)
          end
        else
          mod.log:warn("%s %s slot %d is not as expected; left alone", key, area, index)
        end
      end
    end
  end

  -- The slot objects are changed in place because Untamed Advanced keeps the current map's table.
  local function refreshLegendaries(session)
    local cleared = Flags.getFlag(Space.store or session, nil, Flags.forVersion(version).IDS.FLAG_SYS_GAME_CLEAR)
    for _, row in ipairs(legendaries) do
      if cleared and not Dex.isCaught(session.dex, row.species) then
        put(row.slot, row.species, row.level)
      else
        put(row.slot, changed[row.slot].species)
      end
    end
  end

  -- Ruby and Sapphire only open the National Pokedex through a trade.
  local function openNationalDex(session)
    if version == "emerald" or Dex.nationalEnabled(session) then return end
    for _, row in ipairs(placements) do
      if Dex.isCaught(session.dex, row[5]) and not Dex.inRegional(row[5], version) then
        Dex.enableNational(session)
        -- The scripts keep their own copy of the flags and write it over the session's.
        local ids, store = Flags.forVersion(version), Space.store
        Flags.setFlag(store, nil, ids.IDS.FLAG_SYS_NATIONAL_DEX, true)
        Flags.setVar(store, nil, ids.VAR_IDS.VAR_NATIONAL_DEX, Flags.getVar(session, nil, ids.VAR_IDS.VAR_NATIONAL_DEX))
        return
      end
    end
  end

  local function refresh()
    local session = Runtime.getSession()
    if not (session and session.dex) then return end
    refreshLegendaries(session)
    openNationalDex(session)
  end

  local function loadAndApply(...)
    loadFromMod(...)
    apply()
  end
  Encounters.loadFromMod = loadAndApply
  apply()

  -- The Pokedex map page reads the untouched file otherwise.
  local function findInLiveTables(species, ctx)
    ctx.encounters = Encounters._tables
    return findMapsWithMon(species, ctx)
  end
  Area.findMapsWithMon = findInLiveTables

  -- Mew and Deoxys only keep obeying after a save export or a trade when they carry this mark.
  local OBEDIENCE_MARK = { [151] = true, [410] = true }
  mod.events:on("pokemon.caught", function(event)
    if OBEDIENCE_MARK[event.speciesId] then event.mon.modernFatefulEncounter = true end
  end)

  for _, name in ipairs({ "map.entered", "battle.ended", "pokemon.caught" }) do
    mod.events:on(name, refresh)
  end

  mod.hooks:wrap("evolution.check", function(vanilla, game, mon, evo, trigger)
    if vanilla(game, mon, evo, trigger) then return true end
    local id = evo.methodId
    if not (trigger and trigger.kind == "levelup") then return false end
    if id ~= Evolution.EVO_TRADE and id ~= Evolution.EVO_TRADE_ITEM then return false end
    return Evolution.nativeCheck(id)(game, mon, evo, { kind = "trade" })
  end)

  -- The engine modules outlive a return to the launcher, where this mod may be switched off.
  Game3.reset = function(self, ...)
    restore()
    if Encounters.loadFromMod == loadAndApply then Encounters.loadFromMod = loadFromMod end
    if Area.findMapsWithMon == findInLiveTables then Area.findMapsWithMon = findMapsWithMon end
    Game3.reset = reset
    return reset(self, ...)
  end
end
