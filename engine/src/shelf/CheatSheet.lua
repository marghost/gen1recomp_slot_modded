-- SPDX-License-Identifier: GPL-3.0-or-later
-- The pause menu's BUTTON CHEAT SHEET, written for gen1recomp_slot_modded.
-- Same layout as slot_modded's cheat sheet: a title, page
-- dots, a key chip and its action per row, rows set apart under a rule, and a
-- Page / Back legend.  LEFT / RIGHT (or L1 / R1) turn the page.
--
-- SCREEN & SOUND lists slot's DEFAULT keys: slot keeps them working while a
-- port runs, but they can be remapped in slot's settings.  Its SEL+X row is
-- gen1recomp's own screenshot (src/shelf/Screenshot.lua), on slot's combo.

local CheatSheet = {}

-- Laid out for 640x480, scaled with the window.
local TITLE_PX, TEXT_PX, KEY_PX = 30, 22, 16
local TITLE_MID, DOTS_MID, FIRST_ROW, PITCH = 38, 70, 108, 34
local CHIP_H, CHIP_PAD, CHIP_RADIUS, GAP = 26, 9, 5, 22
local RULE_DROP, LEGEND_Y, LEGEND_GAP = 10, 427, 36
local DOT, DOT_GAP, DOT_DIM = 7, 11, 0.35
local CHIP = { 0xf6 / 255, 0xf4 / 255, 0xef / 255 }
local CHIP_INK = { 0x1a / 255, 0x19 / 255, 0x17 / 255 }
local INK = { 1, 1, 1 }
local GROUND = { 0.10, 0.10, 0.12, 0.97 }

local style

local function loadStyle()
  if style ~= nil then return style end
  local ok, made = pcall(function()
    local dir = "assets/slotshelf/"
    return {
      title = love.graphics.newFont(dir .. "label.ttf", TITLE_PX),
      text = love.graphics.newFont(dir .. "label.ttf", TEXT_PX),
      key = love.graphics.newFont(dir .. "label.ttf", KEY_PX),
      b = love.graphics.newImage(dir .. "buttonlegend_round_b.png"),
    }
  end)
  style = ok and made or false
  return style
end

-- opts.states: the quick_state mod is loaded
function CheatSheet.pages(opts)
  opts = opts or {}
  local pages = {}
  pages[#pages + 1] = {
    title = "IN GAME",
    rows = {
      { "D-PAD", "Move" },
      { "A", "Talk / confirm" },
      { "B", "Cancel / back" },
      { "START", "Game menu" },
      { "SELECT", "Game Boy SELECT" },
      { "R1 / R2", "Game speed up" },
      { "L1 / L2", "Game speed down" },
    },
    afterRule = {
      { "MENU", "This menu" },
      { "Hold MENU", "Quit to gamelist" },
    },
  }
  local menuRows = {
    { "UP / DOWN", "Choose" },
    { "A", "OK" },
    { "B / MENU", "Close the menu" },
  }
  if opts.states then
    pages[#pages + 1] = {
      title = "STATES & THIS MENU",
      rows = {
        { "SEL+R2", "Save state (current slot)" },
        { "SEL+L2", "Load state (current slot)" },
        { "MENU", "Pick 1 of 4 slots" },
        { "IN BATTLE", "Save at the menu, retry" },
        { "CONTINUE", "Auto-loads the newest state" },
      },
      afterRule = menuRows,
    }
  else
    pages[#pages + 1] = { title = "THIS MENU", rows = menuRows, afterRule = {} }
  end
  pages[#pages + 1] = {
    title = "SHELF",
    rows = {
      { "LEFT / RIGHT", "Browse games" },
      { "L1 / R1", "Browse games" },
      { "A / START", "Play game" },
      { "B", "Quit to gamelist" },
      { "SELECT", "Original layout" },
    },
    afterRule = {
      { "L2 + R2", "Back to the shelf" },
    },
  }
  pages[#pages + 1] = {
    title = "SCREEN & SOUND",
    rows = {
      { "SEL+UP / DOWN", "Brightness" },
      { "SEL+LEFT / RIGHT", "Blue light" },
      { "VOL+ / VOL-", "Volume" },
      { "VOL+ + VOL-", "Mute" },
      { "SEL+X", "Screenshot" },
    },
    afterRule = {
      { "Close lid", "Sleep, screen off" },
      { "POWER", "Sleep, screen off" },
    },
  }
  return pages
end

-- ---------------------------------------------------------------- state ---

local pages, page = nil, 1

function CheatSheet.isOpen() return pages ~= nil end

function CheatSheet.open(opts)
  pages, page = CheatSheet.pages(opts), 1
end

function CheatSheet.close() pages = nil end

function CheatSheet.page() return page end
function CheatSheet.pageCount() return pages and #pages or 0 end
function CheatSheet.title() return pages and pages[page].title end

function CheatSheet.turn(step)
  if not pages then return end
  page = (page - 1 + step) % #pages + 1
end

-- ----------------------------------------------------------------- draw ---

local function chipWidth(st, key)
  return math.ceil(st.key:getWidth(key) + 2 * CHIP_PAD)
end

-- the widest chip and the whole row block over every page, so the columns
-- stay put while paging (as slot_modded does)
local function columns(st)
  local keyCol, desc = 0, 0
  for _, p in ipairs(pages) do
    for _, list in ipairs({ p.rows, p.afterRule }) do
      for _, r in ipairs(list) do
        keyCol = math.max(keyCol, chipWidth(st, r[1]))
        desc = math.max(desc, st.text:getWidth(r[2]))
      end
    end
  end
  return keyCol, math.ceil(keyCol + GAP + desc)
end

function CheatSheet.draw()
  if not pages then return end
  local st = loadStyle()
  local g = love.graphics
  local w, h = g.getDimensions()
  local s = math.min(w / 640, h / 480)
  local ox, oy = (w - 640 * s) / 2, (h - 480 * s) / 2
  g.push("all")
  g.origin()
  g.setColor(GROUND)
  g.rectangle("fill", 0, 0, w, h)
  if not st then g.pop() return end
  g.translate(ox, oy)
  g.scale(s, s)

  local sheet = pages[page]
  local function text(font, line, x, mid, colour)
    g.setFont(font)
    g.setColor(colour)
    g.print(line, math.floor(x), math.floor(mid - font:getHeight() / 2))
  end

  text(st.title, sheet.title, (640 - st.title:getWidth(sheet.title)) / 2, TITLE_MID, INK)

  local n = #pages
  local cx = (640 - (n * DOT + (n - 1) * DOT_GAP)) / 2 + DOT / 2
  for i = 1, n do
    g.setColor(1, 1, 1, i == page and 1 or DOT_DIM)
    g.circle("fill", cx, DOTS_MID, DOT / 2)
    cx = cx + DOT + DOT_GAP
  end

  local keyCol, block = columns(st)
  local left = math.floor((640 - block) / 2)
  local descX = left + keyCol + GAP
  local function row(r, mid)
    local cw = chipWidth(st, r[1])
    g.setColor(CHIP)
    g.rectangle("fill", left, math.floor(mid - CHIP_H / 2), cw, CHIP_H, CHIP_RADIUS, CHIP_RADIUS)
    text(st.key, r[1], left + (cw - st.key:getWidth(r[1])) / 2, mid, CHIP_INK)
    text(st.text, r[2], descX, mid, INK)
  end
  local mid = FIRST_ROW
  for _, r in ipairs(sheet.rows) do
    row(r, mid)
    mid = mid + PITCH
  end
  if #sheet.afterRule > 0 then
    local y = math.floor(mid - PITCH / 2 + RULE_DROP)
    g.setColor(1, 1, 1, 0.25)
    g.rectangle("fill", left, y, block, 1)
    mid = mid + 2 * RULE_DROP
    for _, r in ipairs(sheet.afterRule) do
      row(r, mid)
      mid = mid + PITCH
    end
  end

  -- legend: <> Page   (B) Back
  local icon = 24
  local function legendWidth(label) return icon + 6 + st.key:getWidth(label) end
  local total = legendWidth("Page") + LEGEND_GAP + legendWidth("Back")
  local x = math.floor((640 - total) / 2)
  local lm = LEGEND_Y + icon / 2
  g.setColor(INK)
  g.polygon("fill", x + 2, lm, x + 10, lm - 7, x + 10, lm + 7)
  g.polygon("fill", x + icon - 2, lm, x + icon - 10, lm - 7, x + icon - 10, lm + 7)
  text(st.key, "Page", x + icon + 6, lm, INK)
  x = x + legendWidth("Page") + LEGEND_GAP
  g.setColor(1, 1, 1, 1)
  g.draw(st.b, x, LEGEND_Y, 0, icon / st.b:getWidth(), icon / st.b:getHeight())
  text(st.key, "Back", x + icon + 6, lm, INK)
  g.pop()
end

return CheatSheet
