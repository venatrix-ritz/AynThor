local bit = require("bit")

return function()
  local BootModules = require("src.ui.game3.boot_modules")
  local Machine = require("src.ui.game3.rse.gba_machine")
  local Rtc = require("src.core.game3.rtc")
  local Game3 = require("src.core.Game3")
  local update, reset = BootModules.update, Game3.reset
  local SELECT, START = Machine.SELECT_BUTTON, Machine.START_BUTTON

  -- SELECT is part of the title's own button combinations, so it only counts
  -- when it was pressed and let go with nothing else held.
  local function watchSelect(title, state)
    local phase3, alone = title.phase3, false
    title.phase3 = function(self, ...)
      local m = self.m
      if m.heldKeys == SELECT then
        alone = alone or m:joyNew(SELECT)
      elseif m.heldKeys ~= 0 then
        alone = false
      elseif alone then
        alone = false
        state.wantsMenu = true
        m.newKeys = bit.bor(m.newKeys, START)
      end
      return phase3(self, ...)
    end
  end

  local function skipIntro(Boot, state)
    if state.phase ~= Boot.PHASE.INTRO then return end
    state.custom.coldBoot = false
    BootModules.enterTitle(Boot, state)
  end

  local function saveIsReady(state)
    return state.hasContinue and (state.saveStatus or "ok") == "ok"
      and bit.band(Rtc.errorStatus(), Rtc.ERR.FLAG_MASK) == 0
  end

  local function autoContinue(Boot, state, input, dt)
    local c = state.custom
    skipIntro(Boot, state)
    local before = state.phase
    local action = update(Boot, state, input, dt)
    -- The title restarts the intro when its music runs out.
    skipIntro(Boot, state)

    if c.title and c.title ~= state.watchedTitle then
      state.watchedTitle = c.title
      watchSelect(c.title, state)
    end
    if before == Boot.PHASE.TITLE and state.phase == Boot.PHASE.MENU then
      local wantsMenu = state.wantsMenu
      state.wantsMenu = nil
      -- The menu already exists here, so it is what shows if the save fails to load.
      if not wantsMenu and saveIsReady(state) then return { action = "continue" } end
    end
    return action
  end
  BootModules.update = autoContinue

  -- The engine modules outlive a return to the launcher, where this mod may be switched off.
  Game3.reset = function(self, ...)
    if BootModules.update == autoContinue then BootModules.update = update end
    Game3.reset = reset
    return reset(self, ...)
  end
end
