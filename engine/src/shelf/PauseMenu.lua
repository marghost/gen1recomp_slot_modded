-- SPDX-License-Identifier: GPL-3.0-or-later
-- The MENU button's pause menu, written for gen1recomp_slot_modded.
-- A short press of MENU while a game runs (F9 on a keyboard) pauses
-- the game and opens:
--   RESUME / SAVE STATE / LOAD STATE / BEZEL: ON|OFF / BUTTON CHEAT SHEET /
--   QUIT TO GAMELIST
-- BEZEL shows only with the gbc_frame mod loaded: A flips its "bezel"
-- option and saves it the way the MODS screen does (ManagerState:setOption);
-- the menu stays open.
-- QUIT TO GAMELIST closes the game and goes back to slot's game list.
-- The cheat sheet (src/shelf/CheatSheet.lua) pages with LEFT / RIGHT or
-- L1 / R1; B goes back to the menu, MENU closes both.
-- SAVE / LOAD STATE show only when the quick_state mod is loaded; each opens
-- the slot list (quick_state's mod.exports.slots): SLOT 1-4 with the place
-- and time of each, plus AUTO (the quit save) to load.  A saves or loads
-- through mod.exports.save / load; saving over a full slot asks a second A;
-- B goes back to the menu.  In a Gen 2 / Gen 3 battle (quick_state's
-- mod.exports.battleMode) the rows read SAVE / LOAD BATTLE STATE and act at
-- once on the battle's one in-memory state, with no list.
-- QUIT TO GAMELIST asks for a second
-- A, then save a state in the AUTO slot first (PauseMenu.saveForQuit,
-- through quick_state's mod.exports.save).  If the game refuses the state at that moment (a text
-- box open, the player walking...) the row says so and a third A quits
-- without it.  main.lua's love.quit calls saveForQuit too, which covers
-- slot's hold-MENU: slot sends SIGTERM, SDL turns it into a quit event, and
-- slot waits 3 s before it kills the game.
--
-- Sound pauses with the game.  It resumes one source at a time, as the
-- engine resumes its own music: love.audio.play(list) with the engine's
-- queueable music sources in it crashed LÖVE in Gold.
--
-- slot gives a port no SDL mapping for MENU, so it arrives as a raw joystick
-- button that no gamepad input uses.  SDL numbers a pad's buttons in key code
-- order, and MENU's code sits between START's and L2's, so MENU is an unused
-- number BELOW the highest mapped one (raw 9 on the RG35XXSP).  The other
-- unused numbers come after R2 (VOL+ and the extra code a MENU tap sends) and
-- are left to the game.  POKEPORT_MENU_BUTTON=<n> names the raw button instead.  slot quits the port when MENU is HELD, so the menu opens
-- on the release of a short press, and not when another button joined in
-- (slot's MENU combos).

local CheatSheet = require("src.shelf.CheatSheet")

local PauseMenu = {}

local SHORT_PRESS = 0.6 -- seconds
-- MENU only closes the menu with a press that began after it opened and at
-- least this long after: one tap must never open and close it.
local REOPEN_GUARD = 0.5 -- seconds
-- POKEPORT_PAUSE_LOG=1 writes each event to this file in the save folder
-- (first 400 lines per launch); off by default to spare the SD card
local LOG_FILE = "pause_menu_log.txt"
local LOG_TO_FILE = os.getenv("POKEPORT_PAUSE_LOG") == "1"
local GAMEPAD_INPUTS = {
  "a", "b", "x", "y", "back", "guide", "start", "leftstick", "rightstick",
  "leftshoulder", "rightshoulder", "dpup", "dpdown", "dpleft", "dpright",
  "triggerleft", "triggerright",
}

local open = false
local openedAt = 0
local logLines = 0

-- print alone is lost on the console (stdout is buffered and slot stops the
-- game), so with POKEPORT_PAUSE_LOG=1 each line also goes to LOG_FILE.
local function log(fmt, ...)
  local line = ("%.3f "):format(love.timer.getTime()) .. fmt:format(...)
  print("pause menu: " .. line)
  if not LOG_TO_FILE or logLines >= 400 then return end
  pcall(io.stdout.flush, io.stdout)
  if logLines == 0 then pcall(love.filesystem.write, LOG_FILE, "") end
  logLines = logLines + 1
  pcall(love.filesystem.append, LOG_FILE, line .. "\n")
end
local items, cursor, confirming = {}, 1, false
-- confirming: false, true ("SURE? PRESS A") or "unsaved" (the state was refused)
local QUIT_SAVE_REUSE = 3 -- s: love.quit right after the menu saved does not save again
local quitSavedAt = -math.huge
local withStates = false
-- the slot list: { what = "save"|"load", rows = slots, cursor, confirming }
local picker
local swallowPad, swallowKey = {}, {}
local menuDown -- { joystick id, button, at, spoiled }
local mappedCache = {}
local pausedSources
local style

-- ---------------------------------------------------------------- MENU ---

local function mappedButtons(joystick)
  local id = joystick:getID()
  if mappedCache[id] then return mappedCache[id] end
  local set, highest = {}, 0
  for _, name in ipairs(GAMEPAD_INPUTS) do
    local ok, kind, index = pcall(joystick.getGamepadMapping, joystick, name)
    if ok and kind == "button" and index then
      set[index] = true
      if index > highest then highest = index end
    end
  end
  set.highest = highest
  mappedCache[id] = set
  return set
end

local function isMenuButton(joystick, button)
  local forced = tonumber(os.getenv("POKEPORT_MENU_BUTTON") or "")
  if forced then return button == forced end
  local ok, isPad = pcall(joystick.isGamepad, joystick)
  if not (ok and isPad) then return false end
  local mapped = mappedButtons(joystick)
  return not mapped[button] and button < mapped.highest
end

function PauseMenu.forgetJoystick(joystick)
  if joystick then mappedCache[joystick:getID()] = nil end
end

-- ---------------------------------------------------------- open/close ---

local function hasMod(game, id)
  local ok, loaded = pcall(function() return game.mods:status().loaded end)
  if not ok or type(loaded) ~= "table" then return false end
  for _, m in ipairs(loaded) do
    if m.id == id then return true end
  end
  return false
end

local function hasQuickState(game) return hasMod(game, "quick_state") end

local FRAME_MOD = "gbc_frame"

local function modOption(game, modId, key, default)
  local ok, v = pcall(function() return game.mods.modOptions[modId][key] end)
  if ok and v ~= nil then return v end
  return default
end

-- the MODS screen's setOption (src/mods/ManagerState.lua), without its UI
local function setModOption(game, modId, key, value)
  local save = game.save
  if save and type(save.options) == "table" then
    save.options.modOptions = save.options.modOptions or {}
    local t = save.options.modOptions
    t[modId] = t[modId] or {}
    t[modId][key] = value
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

local function bezelLabel(game)
  return modOption(game, FRAME_MOD, "bezel", false) == true and "BEZEL: ON" or "BEZEL: OFF"
end

local inBattle = false

local function build(game)
  items = { { id = "resume", label = "RESUME" } }
  withStates = hasQuickState(game)
  inBattle = false
  if withStates then
    local ok, fn = pcall(function() return game.mods.exports.quick_state.battleMode end)
    if ok and type(fn) == "function" then
      local okMode, on = pcall(fn, game)
      inBattle = okMode and on == true
    end
    local tag = inBattle and "BATTLE " or ""
    items[#items + 1] = { id = "save", label = "SAVE " .. tag .. "STATE" }
    items[#items + 1] = { id = "load", label = "LOAD " .. tag .. "STATE" }
  end
  if hasMod(game, FRAME_MOD) then
    items[#items + 1] = { id = "bezel", label = bezelLabel(game) }
  end
  items[#items + 1] = { id = "cheats", label = "BUTTON CHEAT SHEET" }
  items[#items + 1] = { id = "quit", label = "QUIT TO GAMELIST", confirm = true }
end

function PauseMenu.isOpen() return open end
-- the slot list while it shows, else nil (for tests)
function PauseMenu.picker() return picker end

function PauseMenu.open(game)
  if open or not game then return end
  build(game)
  cursor, confirming, open = 1, false, true
  openedAt = love.timer.getTime()
  local ok, sources = pcall(love.audio.pause)
  pausedSources = ok and sources or nil
  log("open")
end

function PauseMenu.close(why)
  if not open then return end
  log("close (%s)", why or "menu item")
  open, confirming, picker = false, false, nil
  CheatSheet.close()
  for _, src in ipairs(pausedSources or {}) do pcall(src.play, src) end
  pausedSources = nil
end

-- Saves a quick_state state before a quit.  Returns ok, message.  Safe to
-- call with no game or without quick_state (returns false).
function PauseMenu.saveForQuit(game, why)
  if not game then return false, "NO GAME" end
  local now = love.timer.getTime()
  if now - quitSavedAt < QUIT_SAVE_REUSE then return true, "ALREADY SAVED" end
  local okExp, save = pcall(function() return game.mods.exports.quick_state.save end)
  if not okExp or type(save) ~= "function" then
    log("save on %s: quick_state is not loaded", why or "quit")
    return false, "NO QUICK STATE"
  end
  local ok, saved, text = pcall(save, game, "auto")
  if not ok then saved, text = false, tostring(saved) end
  if saved then quitSavedAt = now end
  log("save on %s: %s", why or "quit", tostring(text))
  return saved == true, text
end

local function statesExport(game, name)
  local ok, fn = pcall(function() return game.mods.exports.quick_state[name] end)
  if ok and type(fn) == "function" then return fn end
  return nil
end

local function openPicker(game, what)
  local slots, current = statesExport(game, "slots"), statesExport(game, "current")
  if not slots then return end
  local okRows, rows = pcall(slots, game)
  if not okRows or type(rows) ~= "table" then return end
  if what == "save" then
    -- the AUTO slot is only written by a quit
    for i = #rows, 1, -1 do
      if rows[i].slot == "auto" then table.remove(rows, i) end
    end
  end
  local okCur, cur = false, nil
  if current then okCur, cur = pcall(current, game) end
  local at = 1
  for i, row in ipairs(rows) do
    if okCur and row.slot == cur then at = i end
  end
  picker = { what = what, rows = rows, cursor = at, confirming = false }
  log("slot list (%s)", what)
end

local function pickerChoose(host)
  local row = picker.rows[picker.cursor]
  if not row then return end
  if picker.what == "load" and not row.createdAt then return end
  if picker.what == "save" and row.createdAt and not picker.confirming then
    picker.confirming = true
    return
  end
  local what, slot = picker.what, row.slot
  local fn = statesExport(host.game, what)
  PauseMenu.close()
  if fn then
    local ok, err = pcall(fn, host.game, slot)
    if not ok then log("%s %s failed: %s", what, tostring(slot), tostring(err)) end
    log("%s %s", what, tostring(slot))
  end
end

local function pickerAct(what, host)
  if what == "up" or what == "down" then
    picker.confirming = false
    local n = #picker.rows
    picker.cursor = (picker.cursor - 1 + (what == "up" and -1 or 1)) % n + 1
  elseif what == "choose" then
    pickerChoose(host)
  elseif what == "back" then
    picker = nil
  end
end

-- host = { game = Game, quit = fn }
local function choose(host)
  local item = items[cursor]
  if not item then return end
  if item.confirm and not confirming then
    confirming = true
    return
  end
  if item.confirm and confirming == true and withStates then
    if not PauseMenu.saveForQuit(host.game, "menu quit") then
      confirming = "unsaved"
      return
    end
  end
  if item.id == "cheats" then
    CheatSheet.open({ states = withStates })
    return
  end
  if (item.id == "save" or item.id == "load") and inBattle then
    local fn = statesExport(host.game, item.id)
    PauseMenu.close()
    if fn then
      local ok, err = pcall(fn, host.game, "battle")
      if not ok then log("battle %s failed: %s", item.id, tostring(err)) end
    end
    return
  end
  if item.id == "save" or item.id == "load" then
    openPicker(host.game, item.id)
    return
  end
  if item.id == "bezel" then
    local on = modOption(host.game, FRAME_MOD, "bezel", false) == true
    setModOption(host.game, FRAME_MOD, "bezel", not on)
    item.label = bezelLabel(host.game)
    log("bezel %s", on and "off" or "on")
    return
  end
  PauseMenu.close()
  if item.id == "quit" then
    host.quit()
  end
end

local function move(step)
  confirming = false
  cursor = (cursor - 1 + step) % #items + 1
end

local NAV = {
  dpup = "up", dpdown = "down", a = "choose", b = "back", start = "back",
  guide = "back",
  up = "up", down = "down", ["return"] = "choose", kpenter = "choose",
  z = "choose", space = "choose", x = "back", escape = "back",
  backspace = "back", f9 = "back",
}

-- on the cheat sheet: pages, and B back to the menu
local SHEET_NAV = {
  dpleft = "prev", dpright = "next", leftshoulder = "prev", rightshoulder = "next",
  b = "back", guide = "close", start = "back",
  left = "prev", right = "next", x = "back", escape = "back", backspace = "back",
  f9 = "close",
}

local function act(what, host)
  if CheatSheet.isOpen() then
    return
  elseif picker then
    -- B on the list goes back to the menu; MENU (f9/guide "back") closes all
    return pickerAct(what, host)
  elseif what == "up" then move(-1)
  elseif what == "down" then move(1)
  elseif what == "choose" then choose(host)
  elseif what == "back" then PauseMenu.close("back button")
  end
end

-- --------------------------------------------------------------- input ---
-- Each returns true when the event is the menu's, and the caller drops it.

local function joyName(joystick)
  local ok, name = pcall(joystick.getName, joystick)
  return ("%d %s"):format(joystick:getID(), ok and tostring(name) or "?")
end

function PauseMenu.joystickPressed(joystick, button, host)
  if not host.game then return false end
  local menu = isMenuButton(joystick, button)
  log("raw press %d on pad %s%s", button, joyName(joystick), menu and " (MENU)" or "")
  if menu then
    menuDown = { id = joystick:getID(), button = button,
      at = love.timer.getTime(), spoiled = false }
    return true
  end
  if menuDown then menuDown.spoiled = true end
  return open
end

function PauseMenu.joystickReleased(joystick, button, host)
  local down = menuDown
  log("raw release %d on pad %s", button, joyName(joystick))
  if down and down.id == joystick:getID() and down.button == button then
    menuDown = nil
    local now = love.timer.getTime()
    local short = now - down.at <= SHORT_PRESS
    if host.game and short and not down.spoiled then
      if not open then
        PauseMenu.open(host.game)
      elseif down.at > openedAt and now - openedAt >= REOPEN_GUARD then
        PauseMenu.close("MENU")
      else
        log("MENU ignored: same tap that opened the menu")
      end
    elseif host.game then
      log("MENU ignored: %s", down.spoiled and "another button joined" or "held too long")
    end
    return true
  end
  return open
end

local function sheetAct(what)
  if what == "prev" then CheatSheet.turn(-1)
  elseif what == "next" then CheatSheet.turn(1)
  elseif what == "back" then CheatSheet.close()
  elseif what == "close" then PauseMenu.close("close button")
  end
end

local function nav(name, host)
  if CheatSheet.isOpen() then return sheetAct(SHEET_NAV[name]) end
  act(NAV[name], host)
end

function PauseMenu.padPressed(button, host)
  if menuDown then menuDown.spoiled = true end
  if not open then
    if button == "guide" and host.game then
      PauseMenu.open(host.game)
      swallowPad[button] = true
      return true
    end
    return false
  end
  swallowPad[button] = true
  log("pad %s", button)
  nav(button, host)
  return true
end

function PauseMenu.padReleased(button)
  if swallowPad[button] then
    swallowPad[button] = nil
    return true
  end
  return open
end

function PauseMenu.padAxis(axis, value)
  if menuDown and math.abs(tonumber(value) or 0) > 0.4 then menuDown.spoiled = true end
  return open
end

function PauseMenu.keyPressed(key, host)
  if not open then
    if key == "f9" and host.game then
      PauseMenu.open(host.game)
      swallowKey[key] = true
      return true
    end
    return false
  end
  swallowKey[key] = true
  log("key %s", key)
  nav(key, host)
  return true
end

function PauseMenu.keyReleased(key)
  if swallowKey[key] then
    swallowKey[key] = nil
    return true
  end
  return open
end

-- ---------------------------------------------------------------- draw ---

local function loadStyle()
  if style ~= nil then return style end
  local ok, made = pcall(function()
    local dir = "assets/slotshelf/"
    return {
      font = love.graphics.newFont(dir .. "label.ttf", 22),
      small = love.graphics.newFont(dir .. "label.ttf", 14),
      a = love.graphics.newImage(dir .. "buttonlegend_round_a.png"),
      b = love.graphics.newImage(dir .. "buttonlegend_round_b.png"),
    }
  end)
  style = ok and made or false
  return style
end

local function legend(st, img, text, x, y, s)
  local icon = 24 * s
  love.graphics.draw(img, x, y, 0, icon / img:getWidth(), icon / img:getHeight())
  love.graphics.setFont(st.small)
  love.graphics.print(text, x + icon + 6 * s,
    y + (icon - st.small:getHeight() * s) / 2, 0, s, s)
  return x + icon + 6 * s + st.small:getWidth(text) * s
end

local function when(createdAt)
  return (os.date("%b %d  %H:%M", createdAt) or ""):upper()
end

local function fitText(font, text, width, s)
  if font:getWidth(text) * s <= width then return text end
  while #text > 1 and font:getWidth(text .. "...") * s > width do
    text = text:sub(1, -2)
  end
  return text .. "..."
end

local function drawPicker(st, w, h, s)
  local g = love.graphics
  local rows = picker.rows
  local rowH = 54 * s
  local boxW = 440 * s
  local top = 56 * s
  local boxH = top + rowH * #rows + 60 * s
  local bx = math.floor((w - boxW) / 2)
  local by = math.floor((h - boxH) / 2)
  g.setColor(0.10, 0.10, 0.12, 0.95)
  g.rectangle("fill", bx, by, boxW, boxH, 12 * s, 12 * s)

  local title = picker.what == "save" and "SAVE STATE" or "LOAD STATE"
  g.setFont(st.font)
  g.setColor(1, 1, 1, 1)
  g.print(title, math.floor(bx + (boxW - st.font:getWidth(title) * s) / 2),
    math.floor(by + 16 * s), 0, s, s)

  for i, row in ipairs(rows) do
    local ry = by + top + (i - 1) * rowH
    local selected = i == picker.cursor
    local empty = row.createdAt == nil
    if selected then
      g.setColor(1, 1, 1, 0.14)
      g.rectangle("fill", bx + 12 * s, ry, boxW - 24 * s, rowH - 6 * s, 8 * s, 8 * s)
    end
    local main, sub
    if selected and picker.confirming then
      main, sub = row.label .. ": OVERWRITE?", "PRESS A AGAIN"
      g.setColor(1, 0.80, 0.30, 1)
    elseif empty then
      main, sub = row.label, row.slot == "auto" and "SAVED WHEN YOU QUIT" or "EMPTY"
      g.setColor(selected and 0.85 or 0.50, selected and 0.85 or 0.50,
        selected and 0.87 or 0.52, 1)
    else
      local place = tostring(row.place or ""):gsub("%s+", " ")
      main, sub = row.label .. "  " .. place, when(row.createdAt)
      if selected then g.setColor(1, 1, 1, 1) else g.setColor(0.70, 0.70, 0.72, 1) end
    end
    local tx = bx + 26 * s
    local inner = boxW - 52 * s
    g.setFont(st.font)
    g.print(fitText(st.font, main, inner, s), math.floor(tx), math.floor(ry + 4 * s), 0, s, s)
    g.setFont(st.small)
    g.print(fitText(st.small, sub, inner, s), math.floor(tx),
      math.floor(ry + 6 * s + st.font:getHeight() * s), 0, s, s)
  end

  g.setColor(1, 1, 1, 1)
  local ok = picker.what == "save" and "SAVE" or "LOAD"
  local ly = by + boxH - 40 * s
  local total = 24 * s * 2 + 6 * s * 2 + 24 * s
    + (st.small:getWidth("BACK") + st.small:getWidth(ok)) * s
  local lx = bx + (boxW - total) / 2
  lx = legend(st, st.b, "BACK", lx, ly, s) + 24 * s
  legend(st, st.a, ok, lx, ly, s)
end

function PauseMenu.draw()
  if not open then return end
  if CheatSheet.isOpen() then return CheatSheet.draw() end
  local st = loadStyle()
  local g = love.graphics
  local w, h = g.getDimensions()
  local s = math.max(1, math.min(w / 640, h / 480))
  g.push("all")
  g.origin()
  g.setColor(0, 0, 0, 0.6)
  g.rectangle("fill", 0, 0, w, h)
  if not st then g.pop() return end
  if picker then
    drawPicker(st, w, h, s)
    g.pop()
    return
  end

  local font = st.font
  local rowH = 44 * s
  local boxW = 300 * s
  local boxH = rowH * #items + 72 * s
  local bx = math.floor((w - boxW) / 2)
  local by = math.floor((h - boxH) / 2)
  g.setColor(0.10, 0.10, 0.12, 0.95)
  g.rectangle("fill", bx, by, boxW, boxH, 12 * s, 12 * s)

  g.setFont(font)
  for i, item in ipairs(items) do
    local ry = by + 16 * s + (i - 1) * rowH
    local label = item.label
    if i == cursor and confirming == "unsaved" then
      label = "NOT SAVED! A QUITS"
    elseif i == cursor and confirming then
      label = "SURE? PRESS A"
    end
    if i == cursor then
      g.setColor(1, 1, 1, 0.14)
      g.rectangle("fill", bx + 12 * s, ry, boxW - 24 * s, rowH - 6 * s, 8 * s, 8 * s)
      if confirming == "unsaved" then
        g.setColor(1, 0.45, 0.40, 1)
      elseif confirming then
        g.setColor(1, 0.80, 0.30, 1)
      else
        g.setColor(1, 1, 1, 1)
      end
    else
      g.setColor(0.70, 0.70, 0.72, 1)
    end
    local tw = font:getWidth(label) * s
    g.print(label, math.floor(bx + (boxW - tw) / 2),
      math.floor(ry + (rowH - 6 * s - font:getHeight() * s) / 2), 0, s, s)
  end

  g.setColor(1, 1, 1, 1)
  local ly = by + boxH - 40 * s
  local total = 24 * s * 2 + 6 * s * 2 + 24 * s
    + (st.small:getWidth("BACK") + st.small:getWidth("OK")) * s
  local lx = bx + (boxW - total) / 2
  lx = legend(st, st.b, "BACK", lx, ly, s) + 24 * s
  legend(st, st.a, "OK", lx, ly, s)
  g.pop()
end

return PauseMenu
