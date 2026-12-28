-- SPDX-License-Identifier: GPL-3.0-or-later
-- RG35XXSP Presets: display settings applied every time a game starts or loads.
-- Changes made in OPTIONS still work for the rest of that session.
-- With the SuperVoxel69 mod installed, tilt is left alone (the voxel view
-- needs it off), and a game that has no VOXEL level yet starts on MEDIUM
-- (the mod's own default is HIGH).  A level picked in VOXEL SETTINGS is kept.

local SHARED = {
  tilt = 2,
  performance = "high",
}
local GEN1 = {
  colors = "redpp",
}
local VOXEL_MOD = "supervoxel69"
local VOXEL_START = 2 -- 1 HIGH, 2 MEDIUM, 3 LOW, 4 POTATO

return function(mod)
  local function apply(opts)
    if type(opts) ~= "table" then return end
    local voxel = mod.find and mod.find(VOXEL_MOD) ~= nil
    for k, v in pairs(SHARED) do
      if not (voxel and k == "tilt") then opts[k] = v end
    end
    if mod.generation == 1 then
      for k, v in pairs(GEN1) do opts[k] = v end
    end
    if voxel then
      if type(opts.pipelines) ~= "table" then opts.pipelines = {} end
      if opts.pipelines[VOXEL_MOD] == nil then opts.pipelines[VOXEL_MOD] = VOXEL_START end
    end
  end

  if mod.generation == 1 then
    mod.events:on("save.created", function(ev) apply(ev.save and ev.save.options) end)
    mod.events:on("save.loading", function(ev) apply(ev.raw and ev.raw.options) end)
  elseif mod.generation == 2 then
    mod.events:on("game.ready", function(ev)
      local game = ev.game
      apply(game.options)
      if game.save then game.save.options = game.options end
      game:applyOptions()
    end)
  end
end
