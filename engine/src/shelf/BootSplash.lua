-- SPDX-License-Identifier: GPL-3.0-or-later
-- The loading screen gen1recomp shows the moment it starts on the console,
-- written for gen1recomp_slot_modded.  slot shows the port's
-- screenshot.png (the same picture, as a card) until the game draws; this
-- puts the picture full screen at once and spins its loading dots while
-- main.lua loads, until the shelf draws its first frame.
-- On only with POKEPORT_BOOT_SPLASH=1 (ports/rg35xxsp-slot/Gen1recomp.sh),
-- which also skips the launcher's G1R Deluxe splash video (main.lua).
-- A game cart (POKEPORT_GAME) boots its game before the first frame, and
-- the game switches the window's fullscreen mode as it loads, which can leave
-- the console's screen black until the game draws: while the picture is up,
-- it is drawn again right after any such switch.  log.txt gets one line when
-- it first shows, when it is drawn again, and when it ends.
-- The picture is assets/slotshelf/boot_splash.png, drawn without the
-- spinner by tools/make_port_boxart.py --splash --no-spinner; the dots and
-- colours below are that script's SPIN_* values.

local BootSplash = {}

local IMAGE = "assets/slotshelf/boot_splash.png"
local GRID_W, GRID_H = 160, 120          -- the art's pixel grid (image is 4x)
local CENTER_X, CENTER_Y = 80, 72
local DOTS = { { 0, -9 }, { 6, -6 }, { 9, 0 }, { 6, 6 }, { 0, 9 }, { -6, 6 }, { -9, 0 }, { -6, -6 } }
local TAIL = { { 255, 246, 160 }, { 255, 214, 64 }, { 232, 150, 32 }, { 236, 120, 110 }, { 214, 120, 190 } }
local DIM = { 196, 184, 240 }
local INK = { 24, 20, 56 }
local EDGE = { 44, 28, 92 }               -- fills the window outside the art
local STEPS_PER_SECOND = 12

local wanted = os.getenv("POKEPORT_BOOT_SPLASH") == "1"
local enabled = wanted
local image
local shownOnce, redraws = false, 0
local startedAt = love and love.timer and love.timer.getTime and love.timer.getTime() or 0
local function since()
  local now = love.timer and love.timer.getTime and love.timer.getTime() or startedAt
  return ("%.1f s"):format(now - startedAt)
end

local function colour(c) love.graphics.setColor(c[1] / 255, c[2] / 255, c[3] / 255, 1) end

-- Draws the loading screen and presents it.  Safe to call any number of
-- times while main.lua loads; does nothing once finish() ran or when off.
function BootSplash.show()
  if not enabled then return end
  local g = love.graphics
  if not (g and love.window and love.window.isOpen and love.window.isOpen()) then return end
  if not image then
    local ok, img = pcall(g.newImage, IMAGE)
    if not ok then
      enabled = false
      print("boot splash: " .. tostring(img))
      return
    end
    img:setFilter("nearest", "nearest")
    image = img
  end
  local w, h = g.getDimensions()
  local s = math.min(w / GRID_W, h / GRID_H)
  local ox = math.floor((w - GRID_W * s) / 2)
  local oy = math.floor((h - GRID_H * s) / 2)
  local frame = math.floor(love.timer.getTime() * STEPS_PER_SECOND) % #DOTS
  g.push("all")
  g.origin()
  g.clear(EDGE[1] / 255, EDGE[2] / 255, EDGE[3] / 255, 1)
  g.setColor(1, 1, 1, 1)
  g.draw(image, ox, oy, 0, s * GRID_W / image:getWidth(), s * GRID_H / image:getHeight())
  for k, d in ipairs(DOTS) do
    local age = (frame - (k - 1)) % #DOTS
    local x, y = CENTER_X + d[1] - 1, CENTER_Y + d[2] - 1
    colour(INK)
    g.rectangle("fill", ox + (x + 1) * s, oy + (y + 1) * s, 3 * s, 3 * s)
    colour(TAIL[age + 1] or DIM)
    g.rectangle("fill", ox + x * s, oy + y * s, 3 * s, 3 * s)
  end
  g.pop()
  g.present()
  if not shownOnce then
    shownOnce = true
    print("boot splash: shown")
  end
end

-- While the picture is up, a fullscreen switch draws it again at once.
if wanted and love and love.window and love.window.setFullscreen then
  local setFullscreen = love.window.setFullscreen
  love.window.setFullscreen = function(...)
    local results = { setFullscreen(...) }
    if enabled then
      redraws = redraws + 1
      BootSplash.show()
    end
    return unpack(results)
  end
end

-- Whether this run uses the loading screen (POKEPORT_BOOT_SPLASH=1), even
-- after finish(): main.lua skips the launcher's splash video then.
function BootSplash.active() return wanted end

-- The shelf (or a game) draws from here on: drop the picture.
function BootSplash.finish()
  if enabled and shownOnce then
    print(("boot splash: off at the first frame (%s, drawn again %d time(s) after a window change)")
      :format(since(), redraws))
  end
  enabled = false
  image = nil
end

return BootSplash
