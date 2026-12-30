-- SPDX-License-Identifier: GPL-3.0-or-later
-- Defaults for the recommended community QoL mods (third-party, not in this
-- repo; slot_modded's one-click install can add them), written for
-- gen1recomp_slot_modded.  The RG35XXSP settings from the README, for each
-- mod that is installed, and only for settings nobody has stored yet, so a
-- setting the player changes in game stays as they set it:
--   * QoL Toggles: RUN (HOLD B), QUICK NURSE, AUTO CUT and INSTANT TEXT on;
--   * Exp Share: GEN 5+;
--   * all five run in Red, Blue and Yellow only: off in the Gen 2 and Gen 3
--     games (START -> MODS turns one back on per game).
-- Saved to options.lua (Exp Share reads the game's options, not the mod
-- loader's copy), and put in the loader's copy too so this start uses them.
-- Called by src/mods/Loader.lua as it reads options.lua, before any mod runs.

local QolDefaults = {}

QolDefaults.MODS = { "qol_toggles", "exp_share", "useful_move_info", "MOVE_MATCHUP", "pokebag_plus" }
QolDefaults.TOGGLES = { run_hold_b = true, quick_nurse = true, auto_cut = true, instant_text = true }
QolDefaults.EXP_SHARE = "gen5"
QolDefaults.OFF_IN = { "gold", "silver", "crystal", "firered", "leafgreen", "ruby", "sapphire", "emerald" }

local function installed(id)
  local fs = love and love.filesystem
  if not (fs and fs.getInfo) then return false end
  local ok, info = pcall(fs.getInfo, "mods/" .. id .. "/manifest.json")
  return ok and info ~= nil
end

local function tableAt(parent, key)
  if type(parent[key]) ~= "table" then parent[key] = {} end
  return parent[key]
end

-- Fills options in place; returns the top-level keys it changed (or nil).
-- `has(id)` says whether a mod is installed (tests pass their own).
function QolDefaults.fill(options, has)
  if type(options) ~= "table" then return nil end
  has = has or installed
  local changed = {}
  if has("qol_toggles") then
    local bucket = tableAt(tableAt(options, "modOptions"), "qol_toggles")
    for key, value in pairs(QolDefaults.TOGGLES) do
      if bucket[key] == nil then
        bucket[key] = value
        changed.modOptions = true
      end
    end
  end
  if has("exp_share") and options.expShare == nil then
    options.expShare = QolDefaults.EXP_SHARE
    changed.expShare = true
  end
  for _, id in ipairs(QolDefaults.MODS) do
    if has(id) then
      local byVersion = tableAt(options, "modsByVersion")
      for _, version in ipairs(QolDefaults.OFF_IN) do
        local perGame = tableAt(byVersion, version)
        if perGame[id] == nil then
          perGame[id] = false
          changed.modsByVersion = true
        end
      end
    end
  end
  if next(changed) == nil then return nil end
  return changed
end

function QolDefaults.apply(options)
  local changed = QolDefaults.fill(options)
  if not changed then return end
  local delta = {}
  for key in pairs(changed) do delta[key] = options[key] end
  local ok, err = pcall(require("src.core.SaveData").saveOptions, delta)
  local keys = {}
  for key in pairs(changed) do keys[#keys + 1] = key end
  table.sort(keys)
  print("qol defaults: set " .. table.concat(keys, ", ") .. (ok and "" or (" (not saved: " .. tostring(err) .. ")")))
end

return QolDefaults
