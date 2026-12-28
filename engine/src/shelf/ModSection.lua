-- SPDX-License-Identifier: GPL-3.0-or-later
-- A mod's own section in START > OPTION, written for gen1recomp_slot_modded.
--
--   ModSection.add(mod, "SV69 3D BATTLES")
--
-- adds one row to the OPTION screen (through the ui.options.rows hook) that
-- opens a page with the mod's own options, the rows it gave
-- mod.options:define (toggle and choice rows).  LEFT / RIGHT or A change a
-- value; it is stored exactly like the MODS screen stores it
-- (src/mods/ManagerState.lua setOption): options.modOptions[modId] and the
-- loader's live copy, then options.lua is written and mod.options_changed is
-- emitted, so mod.options:get sees the new value at once.
--
-- Each generation opens its pages its own way, so the page is pushed the way
-- that generation's OPTION screen pushes its own groups:
--   Gen 1: src/ui/OptionsMenu.lua OptionsMenu.new(game, { rows = ... })
--   Gen 2: src/ui/gen2/OptionsMenu.lua pushGroup (same fields, same BACK row)
--   Gen 3: src/ui/game3/option_menu.lua's page stack (OptionMenu._pages)

local ModSection = {}

local function schema(game, modId)
  local ok, rows = pcall(function() return game.mods.optionSchemas[modId] end)
  return ok and type(rows) == "table" and rows or {}
end

function ModSection.get(game, modId, row)
  local ok, v = pcall(function() return game.mods.modOptions[modId][row.key] end)
  if ok and v ~= nil then return v end
  return row.default
end

local function store(t, modId, key, value)
  if type(t) ~= "table" then return end
  t.modOptions = t.modOptions or {}
  t.modOptions[modId] = t.modOptions[modId] or {}
  t.modOptions[modId][key] = value
end

-- extra: the options table the open OPTION screen edits and writes back
-- itself (Gen 2's screen copy, Gen 3's ctx.options), so it can never write
-- an old value over the new one.
function ModSection.set(game, modId, key, value, extra)
  local seen = {}
  for _, t in ipairs({ game.save and game.save.options, game.options, extra }) do
    if type(t) == "table" and not seen[t] then
      seen[t] = true
      store(t, modId, key, value)
    end
  end
  local loader = game.mods
  if loader then
    loader.modOptions = loader.modOptions or {}
    loader.modOptions[modId] = loader.modOptions[modId] or {}
    loader.modOptions[modId][key] = value
    if loader.events then
      pcall(loader.events.emit, loader.events, "mod.options_changed",
        { mod = modId, key = key, value = value })
    end
  end
  if game.writeOptions then pcall(game.writeOptions, game) end
end

-- The values a row steps through, as { label, value } pairs.
local function choicesOf(row)
  if row.type == "toggle" then return { { "ON", true }, { "OFF", false } } end
  if type(row.choices) == "table" then return row.choices end
  return nil
end

local function indexOf(choices, value)
  for i, c in ipairs(choices) do
    if c[2] == value then return i end
  end
  return 1
end

-- One page row per option.  getGame(arg) turns what the screen passes into
-- the game, getExtra(arg) gives the screen's own options table.
local function pageRows(game, modId, getGame, getExtra)
  local rows = {}
  for _, def in ipairs(schema(game, modId)) do
    local choices = type(def) == "table" and type(def.key) == "string" and choicesOf(def)
    if choices then
      rows[#rows + 1] = {
        id = modId .. ":" .. def.key,
        label = def.label or def.key:upper(),
        value = function(arg)
          local g = getGame(arg)
          return choices[indexOf(choices, ModSection.get(g, modId, def))][1]
        end,
        step = function(arg, dir)
          local g = getGame(arg)
          local i = indexOf(choices, ModSection.get(g, modId, def))
          local n = #choices
          i = ((i - 1 + ((dir or 1) < 0 and -1 or 1)) % n) + 1
          ModSection.set(g, modId, def.key, choices[i][2], getExtra and getExtra(arg))
          return true
        end,
      }
    end
  end
  return rows
end

local function same(g) return g end

local function open1(game, modId)
  local OptionsMenu = require("src.ui.OptionsMenu")
  game.stack:push(OptionsMenu.new(game, { rows = pageRows(game, modId, same) }))
end

local function open2(game, modId)
  local OptionsMenu = require("src.ui.gen2.OptionsMenu")
  local Strings = require("src.core.Strings")
  local parent = game.stack and game.stack.top and game.stack:top()
  local options = parent and parent.options or game.options
  local rows = pageRows(game, modId, same, function() return options end)
  local page = setmetatable({}, OptionsMenu)
  page.game, page.rows, page.options = game, rows, options
  page.index, page.scroll, page.sub = 1, 0, true
  page.view = {}
  for i, row in ipairs(rows) do page.view[i] = row end
  page.view[#page.view + 1] = { label = Strings.source("BACK"), cancel = true, id = "cancel" }
  game.stack:push(page)
end

-- FireRed/LeafGreen's OPTION keeps its pages in OptionMenu._pages, Ruby/
-- Sapphire/Emerald's (src/ui/game3/rse/option_menu.lua) in OptionMenu._st.pages
local function gen3Pages()
  local frlg = package.loaded["src.ui.game3.option_menu"]
  if type(frlg) == "table" and frlg.open and type(frlg._pages) == "table" then
    return frlg._pages
  end
  local rse = package.loaded["src.ui.game3.rse.option_menu"]
  local st = type(rse) == "table" and rse._st
  if type(st) == "table" and type(st.pages) == "table" then return st.pages end
  return nil
end

local function open3(game, modId, title)
  local pages = gen3Pages()
  if not pages then return end
  local rows = pageRows(game, modId,
    function(c) return (type(c) == "table" and c.game) or game end,
    function(c) return type(c) == "table" and c.options or nil end)
  pages[#pages + 1] = { title = title, rows = rows, index = 1, scroll = 0 }
end

function ModSection.add(mod, title)
  local modId = mod.id
  local generation = mod.generation or 1
  mod.hooks:wrap("ui.options.rows", function(next, game, rows)
    local out = next(game, rows)
    if type(out) ~= "table" then return out end
    local count = #pageRows(game, modId, same)
    if count == 0 then return out end
    -- no value on Gen 2, like its own groups: its value column is eight
    -- characters wide
    local value = generation ~= 2 and function()
      return string.format("%d OPTION%s", count, count == 1 and "" or "S")
    end or nil
    -- above a CANCEL row the list carries itself (Gold's), else at the end
    local at = #out + 1
    for i, row in ipairs(out) do
      if type(row) == "table" and (row.cancel or row.id == "cancel") then at = i break end
    end
    table.insert(out, at, {
      id = "slotmod:" .. modId, label = title, group = true, value = value,
      activate = function(g)
        g = g or game
        if generation == 3 then return open3(g, modId, title) end
        if generation == 2 then return open2(g, modId) end
        return open1(g, modId)
      end,
    })
    return out
  end)
end

return ModSection
