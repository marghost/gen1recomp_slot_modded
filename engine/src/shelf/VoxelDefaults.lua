-- SPDX-License-Identifier: GPL-3.0-or-later
-- Defaults for the SuperVoxel69 mod (third-party, not in this repo), written
-- for gen1recomp_slot_modded.  Only when that mod is
-- installed, and only for settings nobody has stored yet:
--   * its quality settings start as its MEDIUM preset's (75% render scale,
--     sky water).  my_presets starts a Gen 1 / Gen 2 game on VOXEL MEDIUM;
--     with the mod's own defaults (100%, full water) the stored level and the
--     settings disagree and the mod switches to CUSTOM at HIGH quality.
--   * the shared VOXEL level starts on MEDIUM.  Gen 3 games read the shared
--     options (Gen 1 too); without a stored level a Gen 3 game started first
--     would take the mod's HIGH and rewrite the shared quality settings.
--   * it starts off for Ruby, Sapphire and Emerald, which have not been tried
--     on the RG35XXSP's small chip (FireRed and LeafGreen run it at MEDIUM);
--     MODS turns it on per game.
-- Called by src/mods/Loader.lua as it reads options.lua, before any mod runs.

local VoxelDefaults = {}

local MOD = "supervoxel69"
local SETTINGS = { renderScale = 75, water = "sky" }
local LEVEL = 2 -- MEDIUM (1 HIGH, 2 MEDIUM, 3 LOW, 4 POTATO)
local OFF = { "ruby", "sapphire", "emerald" }

local function installed()
  local fs = love and love.filesystem
  if not (fs and fs.getInfo) then return false end
  local ok, info = pcall(fs.getInfo, "mods/" .. MOD .. "/manifest.json")
  return ok and info ~= nil
end

function VoxelDefaults.apply(options)
  if type(options) ~= "table" or not installed() then return end
  options.modOptions = type(options.modOptions) == "table" and options.modOptions or {}
  local bucket = options.modOptions[MOD]
  if type(bucket) ~= "table" then
    bucket = {}
    options.modOptions[MOD] = bucket
  end
  for key, value in pairs(SETTINGS) do
    if bucket[key] == nil then bucket[key] = value end
  end
  options.modsByVersion = type(options.modsByVersion) == "table" and options.modsByVersion or {}
  options.pipelines = type(options.pipelines) == "table" and options.pipelines or {}
  if options.pipelines[MOD] == nil then options.pipelines[MOD] = LEVEL end
  for _, version in ipairs(OFF) do
    local perGame = options.modsByVersion[version]
    if type(perGame) ~= "table" then
      perGame = {}
      options.modsByVersion[version] = perGame
    end
    if perGame[MOD] == nil then perGame[MOD] = false end
  end
end

return VoxelDefaults
