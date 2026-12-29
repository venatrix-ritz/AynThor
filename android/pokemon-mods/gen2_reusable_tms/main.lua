return function()
  local Game2 = require("src.core.Game2")
  local consumeItem, reset = Game2.consumeItem, Game2.reset

  -- Only the two teaching paths spend a TM here; selling and tossing use Bag.remove.
  local function keepTms(self, itemId, ...)
    local def = self.data and self.data.items and self.data.items[itemId]
    if def and def.teaches then return end
    return consumeItem(self, itemId, ...)
  end
  Game2.consumeItem = keepTms

  -- The class outlives a return to the launcher, where this mod may be switched off.
  Game2.reset = function(self, ...)
    if Game2.consumeItem == keepTms then Game2.consumeItem = consumeItem end
    Game2.reset = reset
    return reset(self, ...)
  end
end
