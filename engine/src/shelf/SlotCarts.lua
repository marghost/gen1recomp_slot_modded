-- SPDX-License-Identifier: GPL-3.0-or-later
-- One cart per imported game on slot's Ports shelf (gen1recomp_slot_modded).
--
-- Each time the shelf opens (and when a box art download lands) this writes,
-- for every imported game, beside Gen1recomp.sh:
--   * "Pokemon Red G1R.sh" (slot's Ports shelf shows the script's
--     name): sets POKEPORT_GAME and runs Gen1recomp.sh, so the engine boots
--     straight into that game (src/core/LaunchOptions.lua) and quitting goes
--     back to slot's game list;
--   * gen1recomp/gen1recomp_<game>.port.json: the same title for slot's
--     loading screen, the cart's look (slot_cart and slot_shell, which
--     slot_modded v1.16.2-mod.4.0+ reads: a Game Boy, Game Boy Color or GBA
--     cart in the game's plastic), and the cart's label: the game's real cart
--     label from slot's art server, downloaded by the shelf
--     (src/shelf/BoxArt.lua).  It
--     is only written once that label is here: slot makes a port's label
--     once, and without its own art it would fall back to
--     gen1recomp/cover.png.
-- Scripts under an older name (only ours) are removed, with the labels
-- slot made for them, so slot makes new ones.
-- A cart whose game is no longer imported is removed again, but only a
-- script this file wrote (it carries MARKER); a player's own scripts are
-- never touched.
--
-- Only under slot: Gen1recomp.sh exports POKEPORT_SLOT_SCRIPT (its own full
-- path) there.  Anywhere else this does nothing.

local GameVersion = require("src.core.GameVersion")

local SlotCarts = {}

local MARKER = "gen1recomp_slot_modded game cart"

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local body = f:read("*a")
  f:close()
  return body
end

-- Writes only when the content changed: the card is flash, and an unchanged
-- file keeps slot's own view of it as it was.
local function writeFile(path, body)
  if readFile(path) == body then return false end
  local f, err = io.open(path, "wb")
  if not f then
    print("slot carts: cannot write " .. path .. ": " .. tostring(err))
    return false
  end
  f:write(body)
  f:close()
  return true
end

local function dirOf(path)
  return (path:match("^(.*)/[^/]*$")) or "."
end

local function jsonString(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' end
    if c == "\\" then return "\\\\" end
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

-- The cart each game came on, and its plastic: slot_modded's port.json
-- "slot_cart" and "slot_shell" (a colour, then solid, clear or glitter).
-- Colours are the shelf's own (SlotShelf.lua COLOURS and CLEAR); Crystal is
-- glitter, like the real cart.
SlotCarts.LOOKS = {
  red = { "gb", "c72129 solid" },
  blue = { "gb", "3357b8 solid" },
  yellow = { "gb", "f2c221 solid" },
  gold = { "gb", "c79933 solid" },
  silver = { "gb", "bdbfc7 solid" },
  crystal = { "gbc", "85c4e6 glitter" },
  firered = { "gba", "d1332e clear" },
  leafgreen = { "gba", "339e52 clear" },
  ruby = { "gba", "b22930 clear" },
  sapphire = { "gba", "3654c2 clear" },
  emerald = { "gba", "219e6e clear" },
}

function SlotCarts.title(version)
  local info = GameVersion.info(version) or {}
  return (info.displayName or ("Pokemon " .. (info.label or version))) .. " G1R" -- no brackets: slot hides ( ) and [ ] in a cart's name
end

function SlotCarts.scriptName(version)
  return SlotCarts.title(version) .. ".sh"
end

-- Names the script had before: "Gen1recomp Red.sh" (mod.1.1), then
-- "Pokemon Red Version (G1R).sh" and "Pokemon Red (G1R).sh" (test card only).
local function oldScriptNames(version)
  local info = GameVersion.info(version) or {}
  return {
    "Gen1recomp " .. (info.label or version) .. ".sh",
    (info.displayName or ("Pokemon " .. (info.label or version))) .. " Version (G1R).sh",
    (info.displayName or ("Pokemon " .. (info.label or version))) .. " (G1R).sh",
  }
end

-- Under slot only (Gen1recomp.sh sets it there).
function SlotCarts.active()
  local s = os.getenv("POKEPORT_SLOT_SCRIPT")
  return s ~= nil and s ~= ""
end

function SlotCarts.jsonName(version)
  return "gen1recomp_" .. version .. ".port.json"
end

function SlotCarts.script(version, launcher)
  return table.concat({
    "#!/bin/bash",
    "# " .. SlotCarts.title(version) .. ": gen1recomp straight into this game.",
    "# " .. MARKER .. ": made by the gen1recomp shelf (src/shelf/SlotCarts.lua),",
    "# which removes it again when the game is no longer imported.",
    "export POKEPORT_GAME=" .. version,
    'exec "${BASH:-bash}" "$(cd "$(dirname "$0")" && pwd)/' .. launcher .. '" "$@"',
    "",
  }, "\n")
end

function SlotCarts.portJson(version, cover)
  local title = SlotCarts.title(version)
  local look = SlotCarts.LOOKS[version]
  local lookLines = {}
  if look then
    lookLines = {
      '    "slot_cart": ' .. jsonString(look[1]) .. ",",
      '    "slot_shell": ' .. jsonString(look[2]) .. ",",
    }
  end
  local lines = {
    "{",
    '  "version": 2,',
    '  "name": ' .. jsonString("gen1recomp_" .. version .. ".zip") .. ",",
    '  "items": [' .. jsonString(SlotCarts.scriptName(version)) .. "],",
    '  "items_opt": null,',
    '  "attr": {',
    '    "title": ' .. jsonString(title) .. ",",
    "LOOK",
    '    "desc": ' .. jsonString(title .. ": gen1recomp_slot_modded, made by its shelf for this imported game.") .. ",",
    '    "inst": "Made by the gen1recomp shelf for an imported game.",',
    '    "genres": ["adventure", "rpg"],',
    '    "porter": ["gen1recomp", "marghost"],',
    '    "image": {',
    '      "covers": [' .. jsonString(cover) .. "]",
    "    },",
    '    "rtr": true,',
    '    "runtime": null,',
    '    "reqs": [],',
    '    "arch": ["aarch64"]',
    "  }",
    "}",
    "",
  }
  local out = {}
  for _, line in ipairs(lines) do
    if line == "LOOK" then
      for _, l in ipairs(lookLines) do out[#out + 1] = l end
    else
      out[#out + 1] = line
    end
  end
  return table.concat(out, "\n")
end

-- The box art path as port.json gives it: relative to the game folder when
-- the art is inside it (portable mode), else absolute.
local function coverPath(gameDir, art)
  local prefix = gameDir:gsub("/+$", "") .. "/"
  if art:sub(1, #prefix) == prefix then return art:sub(#prefix + 1) end
  return art
end


-- ready: list of imported versions.  opts (tests): { script = path to
-- Gen1recomp.sh, artPath = fn(version), slotRoot = slot's card root }.  Returns { made = {...},
-- removed = {...} } or nil when not under slot.
function SlotCarts.sync(ready, opts)
  opts = opts or {}
  local launcherPath = opts.script or os.getenv("POKEPORT_SLOT_SCRIPT")
  if not launcherPath or launcherPath == "" then return nil end
  local portsDir = dirOf(launcherPath)
  local launcher = launcherPath:match("([^/]+)$")
  local gameDir = opts.gameDir or (portsDir .. "/gen1recomp")
  local BoxArt = require("src.shelf.BoxArt")
  local artPath = opts.artPath or BoxArt.labelPath
  local slotRoot = opts.slotRoot or os.getenv("SLOT_ROOT") or "/mnt/sdcard"

  local wanted = {}
  for _, version in ipairs(ready or {}) do wanted[version] = true end

  local result = { made = {}, removed = {} }
  for _, version in ipairs(GameVersion.ORDER) do
    local scriptPath = portsDir .. "/" .. SlotCarts.scriptName(version)
    local jsonPath = gameDir .. "/" .. SlotCarts.jsonName(version)
    -- an older name: gone, with slot's label for it (and its cache)
    for _, oldName in ipairs(oldScriptNames(version)) do
      local old = readFile(portsDir .. "/" .. oldName)
      if old and old:find(MARKER, 1, true) then
        local stem = oldName:gsub("%.sh$", "")
        os.remove(portsDir .. "/" .. oldName)
        os.remove(slotRoot .. "/Labels/PORTS/" .. stem .. ".png")
        os.remove(slotRoot .. "/Cache/Labels/PORTS/" .. stem .. ".lz4")
        result.removed[#result.removed + 1] = oldName
      end
    end
    local existing = readFile(scriptPath)
    local ours = existing == nil or existing:find(MARKER, 1, true) ~= nil
    if wanted[version] and ours then
      if writeFile(scriptPath, SlotCarts.script(version, launcher)) then
        result.made[#result.made + 1] = SlotCarts.scriptName(version)
      end
      local art = artPath(version)
      local hadJson = io.open(jsonPath, "rb")
      if hadJson then hadJson:close() end
      if BoxArt.isImage(art) and writeFile(jsonPath, SlotCarts.portJson(version, coverPath(gameDir, art))) then
        result.made[#result.made + 1] = SlotCarts.jsonName(version)
        if not hadJson then
          -- the label came after slot saw the cart (no Wi-Fi at import): slot
          -- cut its label from gen1recomp/cover.png then, and cuts a label
          -- only once, so drop that one and slot cuts the real one
          local stem = SlotCarts.scriptName(version):gsub("%.sh$", "")
          os.remove(slotRoot .. "/Labels/PORTS/" .. stem .. ".png")
          os.remove(slotRoot .. "/Cache/Labels/PORTS/" .. stem .. ".lz4")
        end
      end
    elseif not wanted[version] and existing and ours then
      os.remove(scriptPath)
      os.remove(jsonPath)
      -- and the label slot cut for it, so a new import gets a fresh one
      local stem = SlotCarts.scriptName(version):gsub("%.sh$", "")
      os.remove(slotRoot .. "/Labels/PORTS/" .. stem .. ".png")
      os.remove(slotRoot .. "/Cache/Labels/PORTS/" .. stem .. ".lz4")
      result.removed[#result.removed + 1] = SlotCarts.scriptName(version)
    end
  end
  if #result.made > 0 or #result.removed > 0 then
    print("slot carts: made " .. (#result.made > 0 and table.concat(result.made, ", ") or "nothing")
      .. "; removed " .. (#result.removed > 0 and table.concat(result.removed, ", ") or "nothing"))
  end
  return result
end

return SlotCarts
