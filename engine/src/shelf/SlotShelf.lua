-- SPDX-License-Identifier: GPL-3.0-or-later
-- Slot shelf: a game picker in the style of slot / BaseOS, written from
-- scratch for gen1recomp_slot_modded (it shares no code with
-- the default launcher).  The cart shells, button legends, cartridge-slot bar
-- and Open Sans Bold font come from slot -- see assets/slotshelf/NOTICE.txt.
--
-- One big cart in the middle, LEFT / RIGHT to browse, A or START to play,
-- B to quit back to the OS, SELECT to open the default layout.  Only games
-- whose ROM is imported are shown; each cart wears its game's box art
-- (src/shelf/BoxArt.lua), or its name in slot's font until that art is
-- downloaded.  The GAMES page
-- (src/shelf/GamesMenu.lua) imports the games found on the SD card: it opens
-- at start with POKEPORT_OPEN_IMPORT=1 and with A on the empty shelf.
--
-- main.lua treats this object like the default launcher: every love callback
-- it forwards to the launcher has a method here, most of them no-ops.

local GameVersion = require("src.core.GameVersion")

local SlotShelf = {}
SlotShelf.__index = SlotShelf
SlotShelf.isSlotShelf = true

local BASE_W, BASE_H = 640, 480
local ASSETS = "assets/slotshelf/"
-- The credit LICENSE.MD term 1 requires in any launcher, word for word.
local CREDIT = {
  "Based on the Pokemon Gen 1 Recompilation Project by BOIS CLUB GAMES, LLC",
  "(https://github.com/bryanthaboi/gen1recomp)",
}

local WHITE = { 1, 1, 1 }
local INK = { 0.93, 0.93, 0.95 }
local DIM = { 0.62, 0.62, 0.66 }
local FAINT = { 0.38, 0.38, 0.42 }

-- Cart plastic colours, close to the real cartridges.
local COLOURS = {
  red = { 0.78, 0.13, 0.16 },   blue = { 0.20, 0.34, 0.72 },
  yellow = { 0.95, 0.76, 0.13 }, gold = { 0.78, 0.60, 0.20 },
  silver = { 0.74, 0.75, 0.78 }, crystal = { 0.52, 0.77, 0.90 },
  firered = { 0.82, 0.20, 0.18 }, leafgreen = { 0.20, 0.62, 0.32 },
  ruby = { 0.70, 0.16, 0.19 },   sapphire = { 0.21, 0.33, 0.76 },
  emerald = { 0.13, 0.62, 0.43 },
}

-- Cart shells in slot's art: solid and see-through plastic, the back plate
-- that shows through a clear shell, and the label well inside it.
local SHELLS = {
  gb = { file = "gb_neutral.png", label = { 44, 95, 223, 199 } },
  gbc = { file = "gbc_neutral.png", clear = "gbc_clear.png", interior = "gbc_interior.png",
    label = { 45, 110, 223, 199 } },
  -- slot's label_panel() proportions for its 360x212 GBA cart
  gba = { file = "gba_neutral.png", clear = "gba_clear.png", interior = "gba_interior.png",
    label = { 48, 50, 264, 136 } },
}

-- The real carts of these games are see-through plastic.
local CLEAR = {
  crystal = true, firered = true, leafgreen = true, ruby = true, sapphire = true, emerald = true,
}
local CLEAR_ALPHA = 204 / 255 -- slot's opacity for clear plastic and its interior

local function shellFor(version)
  local gen = GameVersion.generation(version)
  if gen == 3 then return "gba" end
  if version == "crystal" then return "gbc" end
  return "gb"
end

local function titleFor(version)
  local info = GameVersion.info(version) or {}
  return string.upper(info.displayName or info.label or version)
end

local function newImage(path)
  local ok, img = pcall(love.graphics.newImage, path)
  if ok then return img end
  return nil
end

-- slot's overlay blend: the shell art is a neutral grey shading layer, and
-- the game colour is laid over it so highlights stay light and shadows dark.
local function tintedShell(file, colour, alphaScale)
  local ok, data = pcall(love.image.newImageData, ASSETS .. file)
  if not ok then return nil end
  local neutral = 128 / 255
  data:mapPixel(function(_, _, r, g, b, a)
    if a == 0 then return r, g, b, a end
    local out = {}
    for i, base in ipairs({ r, g, b }) do
      local c = colour[i]
      if base >= neutral then
        out[i] = c + (1 - c) * (base - neutral) / (1 - neutral)
      else
        out[i] = c - c * (neutral - base) / neutral
      end
    end
    return out[1], out[2], out[3], a * (alphaScale or 1)
  end)
  local img = love.graphics.newImage(data)
  img:setFilter("linear", "linear")
  return img
end

-- One UTF-8 character at a time (a byte at a time would split "é" or "…",
-- which the importer's step names can hold).
local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"

local function spacedWidth(font, text, spacing)
  local w = 0
  for ch in text:gmatch(UTF8_CHAR) do w = w + font:getWidth(ch) + spacing end
  return math.max(0, w - spacing)
end

local function spacedPrint(font, text, x, y, spacing)
  love.graphics.setFont(font)
  for ch in text:gmatch(UTF8_CHAR) do
    love.graphics.print(ch, math.floor(x + 0.5), math.floor(y + 0.5))
    x = x + font:getWidth(ch) + spacing
  end
end

SlotShelf.spacedPrint = spacedPrint
SlotShelf.spacedWidth = spacedWidth

-- POKEPORT_OPEN_IMPORT opens the GAMES page once per run, not each time the
-- player comes back to the shelf.
local openedFromEnv = false

function SlotShelf.new(hooks)
  local self = setmetatable({}, SlotShelf)
  self.hooks = hooks or {}
  self.index = 1
  self.slide = 0
  self.time = 0
  self.power = { state = "unknown" }
  self.powerAge = math.huge

  local font = ASSETS .. "label.ttf"
  self.fontTitle = love.graphics.newFont(font, 26)
  self.fontBar = love.graphics.newFont(font, 17)
  self.fontLegend = love.graphics.newFont(font, 15)
  self.fontLabel = love.graphics.newFont(font, 20)
  self.fontCredit = love.graphics.newFont(font, 10)

  self.legendA = newImage(ASSETS .. "buttonlegend_round_a.png")
  self.legendB = newImage(ASSETS .. "buttonlegend_round_b.png")
  self.legendY = newImage(ASSETS .. "buttonlegend_round_y.png")
  self.legendStart = newImage(ASSETS .. "buttonlegend_long_start.png")
  self.legendSelect = newImage(ASSETS .. "buttonlegend_long_select.png")
  self.barBack = newImage(ASSETS .. "slot_back_dark.png")
  self.barFront = newImage(ASSETS .. "slot_front_dark.png")

  self:loadGames()

  -- marghost fork: a cart per imported game on slot's Ports shelf (src/shelf/SlotCarts.lua)
  self:syncSlotCarts()
  self:fetchArt()

  if os.getenv("POKEPORT_OPEN_IMPORT") == "1" and not openedFromEnv then
    openedFromEnv = true
    -- opened by slot (its install / gen1recomp Tools): closing the page goes
    -- straight back to slot's Ports shelf
    self:openGames(true)
  end
  return self
end

-- The imported games, one cart each.
function SlotShelf:loadGames()
  self.index = 1
  self.slide = 0
  self.games = {}
  local RomImporter = require("src.import.RomImporter")
  for _, version in ipairs(GameVersion.ORDER) do
    local ok, ready = pcall(RomImporter.isReady, version)
    -- test helper: POKEPORT_SHELF_ALL=1 shows all 11 games, imported or not
    if os.getenv("POKEPORT_SHELF_ALL") == "1" then ok, ready = true, true end
    if ok and ready then
      local kind = shellFor(version)
      local shell = SHELLS[kind]
      local colour = COLOURS[version] or { 0.5, 0.5, 0.5 }
      local clear = CLEAR[version] and shell.clear ~= nil
      self.games[#self.games + 1] = {
        version = version,
        title = titleFor(version),
        shell = shell,
        clear = clear,
        image = tintedShell(clear and shell.clear or shell.file, colour, clear and CLEAR_ALPHA or 1),
        interior = clear and tintedShell(shell.interior, colour, CLEAR_ALPHA) or nil,
        art = require("src.shelf.BoxArt").load(version),
        colour = colour,
      }
    end
  end

  -- Start on the game played last, when the default launcher recorded one.
  local okOpts, opts = pcall(function()
    return require("src.core.SaveData").loadOptions()
  end)
  local last = okOpts and type(opts) == "table" and opts.lastVersion
  for i, game in ipairs(self.games) do
    if game.version == last then self.index = i end
  end
end

-- Fetch the box art of any imported game that has none yet.
function SlotShelf:fetchArt()
  if self.artChannel then return end
  local missing = {}
  for _, game in ipairs(self.games) do
    if not game.art then missing[#missing + 1] = game.version end
  end
  -- and, under slot, the real cart label for its game cart (src/shelf/SlotCarts.lua)
  local labels = {}
  if require("src.shelf.SlotCarts").active() and os.getenv("POKEPORT_SHELF_ALL") ~= "1" then
    local BoxArt = require("src.shelf.BoxArt")
    for _, game in ipairs(self.games) do
      if not BoxArt.isImage(BoxArt.labelPath(game.version)) then labels[#labels + 1] = game.version end
    end
  end
  if (#missing > 0 or #labels > 0) and os.getenv("POKEPORT_SHELF_NO_ART") ~= "1" then
    self.artChannel = require("src.shelf.BoxArt").fetch(missing, labels)
    print("shelf art: fetching " .. table.concat(missing, ", ")
      .. (#labels > 0 and ("; cart labels " .. table.concat(labels, ", ")) or ""))
  end
end

-- The GAMES page: import the games found on the card, remove the gone ones.
-- quitAfter (opened by slot with POKEPORT_OPEN_IMPORT=1): closing the page
-- quits gen1recomp, once the new game carts have their slot labels.
function SlotShelf:openGames(quitAfter)
  if self.gamesMenu or self.leaving then return end
  self.gamesMenu = require("src.shelf.GamesMenu").new(self, {
    fromSlot = quitAfter,
    onClose = function(changed)
      self.gamesMenu = nil
      if changed then
        self:loadGames()
        self:syncSlotCarts()
        self:fetchArt()
      end
      if quitAfter then self:exitToSlot() end
    end,
  })
end

-- Back to slot: at once, or when the box art / cart label download ends
-- (each label lets its game cart get its port.json), at most 60 s; without
-- Wi-Fi the download gives up at once.  A label that did not come is fetched
-- the next time the shelf opens (fetchArt), so a short note says so first.
local EXIT_WAIT = 60
local NOTE_TIME = 3
function SlotShelf:exitToSlot()
  self.exiting = 0
  self.artFailed = false
  print("games page: back to slot" .. (self.artChannel and " after the cart labels" or ""))
end

function SlotShelf:updateExit(dt)
  self.exiting = self.exiting + dt
  if self.exitQuit then return end
  if self.artChannel and self.exiting <= EXIT_WAIT then return end
  if self.artFailed or self.artChannel then
    self.exitNote = self.exitNote or self.exiting
    if self.exiting - self.exitNote < NOTE_TIME then return end
  end
  self.exitQuit = true
  love.event.quit()
end

-- Imported games only (not POKEPORT_SHELF_ALL's extra carts).
function SlotShelf:syncSlotCarts()
  if os.getenv("POKEPORT_SHELF_ALL") == "1" then return end
  local ready = {}
  for _, game in ipairs(self.games) do ready[#ready + 1] = game.version end
  local ok, err = pcall(require("src.shelf.SlotCarts").sync, ready)
  if not ok then print("slot carts: " .. tostring(err)) end
end

-- ---------------------------------------------------------------- actions

function SlotShelf:move(dir)
  local n = #self.games
  if n < 2 then return end
  self.index = (self.index - 1 + dir) % n + 1
  self.slide = dir
end

function SlotShelf:play()
  local game = self.games[self.index]
  if not game and not self.leaving then return self:openGames() end
  if not game or self.leaving then return end
  self.leaving = true
  pcall(function()
    require("src.core.SaveData").saveOptions({ lastVersion = game.version })
  end)
  if self.hooks.boot then self.hooks.boot(game.version) end
end

function SlotShelf:openDefault()
  if self.leaving then return end
  self.leaving = true
  if self.hooks.openDefault then self.hooks.openDefault() end
end

function SlotShelf:quit()
  if self.leaving then return end
  love.event.quit()
end

local ACTIONS = {
  left = function(self) self:move(-1) end,
  right = function(self) self:move(1) end,
  play = function(self) self:play() end,
  start = function(self) self:play() end,
  quit = function(self) self:quit() end,
  default = function(self) self:openDefault() end,
}

function SlotShelf:act(name)
  if self._inputBlocked or not name then return end
  if self.exiting then return end
  if self.gamesMenu then return self.gamesMenu:act(name) end
  local fn = ACTIONS[name]
  if fn then fn(self) end
end

local KEYS = {
  left = "left", a = "left", right = "right", d = "right",
  up = "up", w = "up", down = "down", s = "down",
  ["return"] = "start", kpenter = "start", z = "play", space = "play", c = "all",
  x = "quit", backspace = "quit", escape = "quit",
  tab = "default", lshift = "default", rshift = "default", f8 = "default",
}

local PAD = {
  dpleft = "left", dpright = "right", leftshoulder = "left", rightshoulder = "right",
  dpup = "up", dpdown = "down",
  a = "play", start = "start", b = "quit", y = "all", select = "default",
}

function SlotShelf:keypressed(key) self:act(KEYS[key]) end

function SlotShelf:gamepadpressed(_, button)
  local mapped = require("src.core.GamepadMap").mapLauncherButton(button)
  self:act(PAD[mapped])
end

function SlotShelf:gamepadaxis(_, axis, value)
  if axis ~= "leftx" and axis ~= "lefty" then return end
  local held = axis == "leftx" and "stickHeld" or "stickHeldY"
  if not self[held] and math.abs(value) > 0.6 then
    self[held] = true
    if axis == "leftx" then self:act(value < 0 and "left" or "right")
    else self:act(value < 0 and "up" or "down") end
  elseif math.abs(value) < 0.3 then
    self[held] = false
  end
end

-- Pads without an SDL mapping only send raw joystick events.
function SlotShelf:joystickpressed(joystick, index)
  if joystick and joystick.isGamepad and joystick:isGamepad() then return end
  local button = require("src.core.GamepadMap").mapRawToGamepadButton(index)
  if button then self:gamepadpressed(joystick, button) end
end

function SlotShelf:joystickhat(joystick, _, direction)
  if joystick and joystick.isGamepad and joystick:isGamepad() then return end
  if direction == "l" then self:act("left") elseif direction == "r" then self:act("right")
  elseif direction == "u" then self:act("up") elseif direction == "d" then self:act("down") end
end

function SlotShelf:mousepressed(x, y, button)
  if button ~= 1 or self.gamesMenu then return end
  local s, ox = self:transform()
  local bx = (x - ox) / s
  if bx < BASE_W * 0.25 then self:act("left")
  elseif bx > BASE_W * 0.75 then self:act("right")
  else self:act("play") end
end

function SlotShelf:touchpressed(_, x, y) self:mousepressed(x, y, 1) end

function SlotShelf:filedropped(file)
  -- Importing a ROM belongs to the default layout: hand the file over.
  if self.hooks.openDefault then self.hooks.openDefault(file) end
end

-- Callbacks main.lua forwards to any launcher that the shelf ignores.
function SlotShelf:gamepadreleased() end
function SlotShelf:joystickreleased() end
function SlotShelf:joystickaxis() end
function SlotShelf:touchmoved() end
function SlotShelf:touchreleased() end
function SlotShelf:mousereleased() end
function SlotShelf:mousemoved() end
function SlotShelf:textinput() end

-- ---------------------------------------------------------------- update

-- Test helper, off unless POKEPORT_SHELF_SHOT is set: optionally press the
-- comma-separated actions in POKEPORT_SHELF_PRESS (left, right, play, quit,
-- default), then save one frame to that path and quit.
function SlotShelf:testHarness()
  local shot = os.getenv("POKEPORT_SHELF_SHOT")
  if not shot or self.shotDone then return end
  if not self.shotSized then
    self.shotSized = true
    local w, h = (os.getenv("POKEPORT_WIN") or ""):match("^(%d+)x(%d+)$")
    if w then love.window.setMode(tonumber(w), tonumber(h)) end
    for name in (os.getenv("POKEPORT_SHELF_PRESS") or ""):gmatch("[^,]+") do
      self:act(name)
    end
    self.shotAt = self.time + (tonumber(os.getenv("POKEPORT_SHELF_SHOT_DELAY")) or 1)
    return
  end
  if self.time < self.shotAt then return end
  self.shotDone = true
  love.graphics.captureScreenshot(function(data)
    local f = io.open(shot, "wb")
    if f then f:write(data:encode("png"):getString()); f:close() end
    print("shelf shot: " .. shot .. " games=" .. #self.games
      .. " current=" .. tostring(self.games[self.index] and self.games[self.index].version))
    love.event.quit()
  end)
end

function SlotShelf:pollArt()
  if not self.artChannel then return end
  local msg = self.artChannel:pop()
  while msg do
    if msg == "done" then
      self.artChannel = nil
      return
    end
    if type(msg) == "table" then
      if msg.ok then
        for _, game in ipairs(self.games) do
          if game.version == msg.version then game.art = require("src.shelf.BoxArt").load(game.version) end
        end
        print("shelf art: " .. tostring(msg.version) .. " downloaded")
        -- a cart label: its game cart can get its port.json now
        if tostring(msg.version):find("@label", 1, true) then self:syncSlotCarts() end
      else
        self.artFailed = true
        print("shelf art: " .. tostring(msg.version) .. " failed: " .. tostring(msg.err))
      end
    end
    msg = self.artChannel:pop()
  end
end

function SlotShelf:update(dt)
  self:testHarness()
  self:pollArt()
  if self.exiting then self:updateExit(dt) end
  if self.gamesMenu then self.gamesMenu:update(dt) end
  self.time = self.time + dt
  if self.slide ~= 0 then
    local step = dt / 0.18
    if math.abs(self.slide) <= step then self.slide = 0
    else self.slide = self.slide - step * (self.slide > 0 and 1 or -1) end
  end
  self.powerAge = self.powerAge + dt
  if self.powerAge > 10 then
    self.powerAge = 0
    if love.system and love.system.getPowerInfo then
      local ok, state, percent = pcall(love.system.getPowerInfo)
      if ok then self.power = { state = state, percent = percent } end
    end
  end
end

-- ---------------------------------------------------------------- drawing

function SlotShelf:transform()
  local w, h = love.graphics.getDimensions()
  local s = math.min(w / BASE_W, h / BASE_H)
  return s, (w - BASE_W * s) / 2, (h - BASE_H * s) / 2
end

function SlotShelf:drawLabel(game, x, y, scale)
  local lx, ly, lw, lh = unpack(game.shell.label)
  lx, ly, lw, lh = x + lx * scale, y + ly * scale, lw * scale, lh * scale
  local bg = { 0.92, 0.92, 0.92 }
  love.graphics.setColor(bg[1], bg[2], bg[3], 1)
  love.graphics.rectangle("fill", lx, ly, lw, lh)
  if game.art then
    -- real box art, cropped to fill the label like slot's cover()
    local iw, ih = game.art:getDimensions()
    local k = math.max(lw / iw, lh / ih)
    -- the scissor is in screen pixels, not in the shelf's scaled space
    local sx1, sy1 = love.graphics.transformPoint(lx, ly)
    local sx2, sy2 = love.graphics.transformPoint(lx + lw, ly + lh)
    love.graphics.setScissor(math.floor(sx1), math.floor(sy1),
      math.ceil(sx2 - sx1), math.ceil(sy2 - sy1))
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(game.art, lx + (lw - iw * k) / 2, ly + (lh - ih * k) / 2, 0, k, k)
    love.graphics.setScissor()
  else
    -- no box art yet: the game's name in slot's font (label.ttf)
    local name = game.title:gsub("^POKEMON ", "")
    local font = self.fontLabel
    local tw = font:getWidth(name)
    love.graphics.setColor(0.15, 0.15, 0.18, 1)
    love.graphics.push()
    love.graphics.translate(lx + lw / 2, ly + lh / 2)
    love.graphics.scale(scale)
    love.graphics.setFont(font)
    love.graphics.print(name, -tw / 2, -font:getHeight() / 2)
    love.graphics.pop()
  end
end

function SlotShelf:drawCart(game, cx, top, scale, alpha)
  if not game.image then return end
  local iw, ih = game.image:getDimensions()
  local x = cx - iw * scale / 2
  love.graphics.setColor(0, 0, 0, (game.clear and 0.3 or 0.45) * alpha)
  love.graphics.draw(game.interior or game.image, x + 6 * scale, top + 8 * scale, 0, scale, scale)
  love.graphics.setColor(1, 1, 1, alpha)
  if game.interior then love.graphics.draw(game.interior, x, top, 0, scale, scale) end
  love.graphics.draw(game.image, x, top, 0, scale, scale)
  self:drawLabel(game, x, top, scale)
  if alpha < 1 then
    -- dim the label of a side cart the same way as its shell
    local lx, ly, lw, lh = unpack(game.shell.label)
    love.graphics.setColor(0, 0, 0, 1 - alpha)
    love.graphics.rectangle("fill", x + lx * scale, top + ly * scale, lw * scale, lh * scale)
  end
end

function SlotShelf:drawBattery(x, y)
  local p = self.power
  if type(p.percent) ~= "number" then return x end
  local font = self.fontBar
  if p.state == "charging" then
    love.graphics.setColor(INK)
    love.graphics.polygon("fill", x + 5, y + 2, x, y + 11, x + 4, y + 11, x + 2, y + 18,
      x + 9, y + 8, x + 5, y + 8, x + 8, y + 2)
    x = x + 16
  end
  love.graphics.setColor(INK)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", x + 1, y + 4, 24, 13, 2, 2)
  love.graphics.rectangle("fill", x + 26, y + 8, 3, 5)
  local fill = math.max(0, math.min(1, p.percent / 100))
  love.graphics.rectangle("fill", x + 4, y + 7, 18 * fill, 7)
  x = x + 38
  spacedPrint(font, p.percent .. "%", x, y - 1, 1.5)
  return x + spacedWidth(font, p.percent .. "%", 1.5)
end

-- Draws a button picture and its text; returns the left and right x.
function SlotShelf:drawLegend(img, text, x, y, alignRight)
  local size = 36
  local font = self.fontLegend
  local tw = spacedWidth(font, text, 2)
  local iw = img and img:getWidth() * size / img:getHeight() or 0
  if alignRight then x = x - iw - 10 - tw end
  if img then
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(img, x, y, 0, size / img:getHeight(), size / img:getHeight())
  end
  love.graphics.setColor(INK)
  spacedPrint(font, text, x + iw + 10, y + (size - font:getHeight()) / 2, 2)
  return x, x + iw + 10 + tw
end

function SlotShelf:drawBar()
  local barY = BASE_H - 58
  love.graphics.setColor(1, 1, 1, 1)
  if self.barBack then love.graphics.draw(self.barBack, (BASE_W - self.barBack:getWidth()) / 2, barY) end
  if self.barFront then love.graphics.draw(self.barFront, (BASE_W - self.barFront:getWidth()) / 2, barY) end
  local ly = barY + 11
  local left = { { "b", "QUIT" } }
  local right = { { "a", #self.games > 0 and "PLAY" or "FIND GAMES" } }
  if self.gamesMenu then left, right = self.gamesMenu:legends() end
  if self.exiting then left, right = {}, {} end
  local images = { a = self.legendA, b = self.legendB, y = self.legendY, start = self.legendStart }
  local x = 8
  for _, item in ipairs(left) do
    local _, r = self:drawLegend(images[item[1]], item[2], x, ly, false)
    x = r + 22
  end
  x = BASE_W - 8
  for _, item in ipairs(right) do
    x = self:drawLegend(images[item[1]], item[2], x, ly, true) - 22
  end
end

function SlotShelf:drawTop()
  local y = 10
  self:drawBattery(16, y)
  local clock = os.date("%H:%M")
  love.graphics.setColor(INK)
  spacedPrint(self.fontBar, clock, BASE_W - 16 - spacedWidth(self.fontBar, clock, 1.5), y - 1, 1.5)
  if self.gamesMenu or self.exiting then return end
  -- SELECT hint in the middle of the top bar
  local img, text, font = self.legendSelect, "ORIGINAL LAYOUT", self.fontLegend
  local ih = 24
  local iw = img and img:getWidth() * ih / img:getHeight() or 0
  local total = iw + 8 + spacedWidth(font, text, 2)
  local x = (BASE_W - total) / 2
  if img then
    love.graphics.setColor(1, 1, 1, 0.85)
    love.graphics.draw(img, x, y - 3, 0, ih / img:getHeight(), ih / img:getHeight())
  end
  love.graphics.setColor(DIM)
  spacedPrint(font, text, x + iw + 8, y + (ih - font:getHeight()) / 2 - 3, 2)
end

function SlotShelf:draw()
  local s, ox, oy = self:transform()
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.push("all")
  love.graphics.translate(ox, oy)
  love.graphics.scale(s)

  local n = #self.games
  if self.exiting then
    love.graphics.setColor(INK)
    local a = "BACK TO THE PORTS SHELF"
    spacedPrint(self.fontTitle, a, (BASE_W - spacedWidth(self.fontTitle, a, 3)) / 2, 180, 3)
    love.graphics.setColor(DIM)
    if self.exitNote then
      local b = "NO WI-FI: THE CART LABELS COME"
      local c = "NEXT TIME YOU OPEN GEN1RECOMP"
      spacedPrint(self.fontLegend, b, (BASE_W - spacedWidth(self.fontLegend, b, 2)) / 2, 230, 2)
      spacedPrint(self.fontLegend, c, (BASE_W - spacedWidth(self.fontLegend, c, 2)) / 2, 256, 2)
    elseif self.artChannel then
      local b = "GETTING THE CART LABELS..."
      spacedPrint(self.fontLegend, b, (BASE_W - spacedWidth(self.fontLegend, b, 2)) / 2, 230, 2)
    end
  elseif self.gamesMenu then
    self.gamesMenu:drawBody()
  elseif n == 0 then
    love.graphics.setColor(INK)
    local a = "NO GAMES IMPORTED"
    spacedPrint(self.fontTitle, a, (BASE_W - spacedWidth(self.fontTitle, a, 3)) / 2, 170, 3)
    love.graphics.setColor(DIM)
    local b = "PRESS A TO FIND THE GAMES ON THE SD CARD"
    spacedPrint(self.fontLegend, b, (BASE_W - spacedWidth(self.fontLegend, b, 2)) / 2, 220, 2)
    local c = "OR SELECT FOR THE ORIGINAL LAYOUT"
    spacedPrint(self.fontLegend, c, (BASE_W - spacedWidth(self.fontLegend, c, 2)) / 2, 246, 2)
  else
    local spacing = 330
    local mainScale = 0.82
    local baseline = 340 -- carts sit on this line
    -- Which neighbours to draw, so no game appears twice: 1 game alone,
    -- 2 games side by side, 3-4 one each side, 5+ two each side (the outer
    -- ones only show while sliding).
    local order
    if n == 1 then order = { 0 }
    elseif n == 2 then order = { self.slide > 0 and -1 or 1, 0 }
    elseif n < 5 then order = { -1, 1, 0 }
    else order = { -2, 2, -1, 1, 0 } end
    for _, d in ipairs(order) do
      local i = (self.index - 1 + d) % n + 1
      do
        local game = self.games[i]
        local offset = d + self.slide
        local near = math.max(0, 1 - math.abs(offset))
        local scale = 0.66 + (mainScale - 0.66) * near
        local alpha = 0.45 + 0.55 * near
        local ih = game.image and game.image:getHeight() or 337
        self:drawCart(game, BASE_W / 2 + offset * spacing, baseline - ih * scale, scale, alpha)
      end
    end
    local title = self.games[self.index].title
    love.graphics.setColor(WHITE)
    spacedPrint(self.fontTitle, title, (BASE_W - spacedWidth(self.fontTitle, title, 3)) / 2, 352, 3)
  end

  love.graphics.setColor(FAINT)
  love.graphics.setFont(self.fontCredit)
  for i, line in ipairs(CREDIT) do
    local cw = self.fontCredit:getWidth(line)
    love.graphics.print(line, math.floor((BASE_W - cw) / 2), 390 + (i - 1) * 13)
  end

  self:drawTop()
  self:drawBar()
  love.graphics.pop()
end

return SlotShelf
