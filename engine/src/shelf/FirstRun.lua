-- SPDX-License-Identifier: GPL-3.0-or-later
-- Settings gen1recomp_slot_modded gives a brand-new install, written for
-- gen1recomp_slot_modded: only at the very first start, while options.lua
-- does not exist yet (slot_modded's one-click install, or the first start of
-- a hand-made install), so an update never changes a setting the player
-- already has:
--   * TEXT SPEED 5 (the engine's default is 3).
-- Called by main.lua at the start of love.load, before anything writes
-- options.lua.

local FirstRun = {}

FirstRun.OPTIONS = { textSpeed = 5 }

function FirstRun.apply()
  local SaveData = require("src.core.SaveData")
  local fs = SaveData.persistenceFs()
  if not fs or not fs.getInfo or fs.getInfo(SaveData.OPTIONS_FILENAME) then return end
  local delta = {}
  for k, v in pairs(FirstRun.OPTIONS) do delta[k] = v end
  local ok, err = pcall(SaveData.saveOptions, delta)
  print("first run: " .. (ok and "text speed 5" or ("options not written: " .. tostring(err))))
end

return FirstRun
