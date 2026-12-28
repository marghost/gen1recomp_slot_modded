-- SPDX-License-Identifier: GPL-3.0-or-later
-- Which game picker opens: the slot-style shelf (src/shelf/SlotShelf.lua) or
-- the original launcher.  Written for gen1recomp_slot_modded.
--
-- The shelf is the default: every start and every return from a game opens
-- it.  SELECT on the shelf visits the original launcher; L2 + R2 held
-- together there (or F8 on a keyboard) comes back, and a small hint drawn
-- over the original launcher says so.  POKEPORT_LAUNCHER_STYLE=default
-- skips the shelf for one run (handy for PC tests).
--
-- Triggers reach LÖVE either as gamepad axes or as buttons depending on the
-- pad, so both are tracked here.

local LauncherStyle = {}

local TRIGGER_ON, TRIGGER_OFF = 0.4, 0.2
local held = { triggerleft = false, triggerright = false }
local TRIGGER_NAMES = {
  triggerleft = "triggerleft", lefttrigger = "triggerleft",
  triggerright = "triggerright", righttrigger = "triggerright",
}

-- The shelf only stands in for a plain launcher.  Requests that need a
-- specific part of the original launcher (a tab, an invite, a mod update
-- before a shortcut boot, crash recovery on the BOX tab) keep it.
function LauncherStyle.wantsShelf(launcherOpts)
  if os.getenv("POKEPORT_LAUNCHER_STYLE") == "default" then return false end
  if type(launcherOpts) == "table"
      and (launcherOpts.initialTab or launcherOpts.invite or launcherOpts.onBoot) then
    return false
  end
  return true
end

local function bothHeld()
  return held.triggerleft and held.triggerright
end

-- Feed every pad event seen while the original launcher is up.  Returns
-- true on the event that completes L2 + R2, which the caller then swallows.
function LauncherStyle.padPressed(button)
  local name = TRIGGER_NAMES[button]
  if not name then return false end
  local was = bothHeld()
  held[name] = true
  return bothHeld() and not was
end

function LauncherStyle.padReleased(button)
  local name = TRIGGER_NAMES[button]
  if name then held[name] = false end
end

function LauncherStyle.padAxis(axis, value)
  local name = TRIGGER_NAMES[axis]
  if not name then return false end
  value = tonumber(value) or 0
  local was = bothHeld()
  if not held[name] and value >= TRIGGER_ON then
    held[name] = true
  elseif held[name] and value <= TRIGGER_OFF then
    held[name] = false
  end
  return bothHeld() and not was
end

function LauncherStyle.keyPressed(key)
  return key == "f8"
end

function LauncherStyle.reset()
  held.triggerleft, held.triggerright = false, false
end

-- "[L2] + [R2] SHELF", centred at the top of the original launcher, in the
-- free band between its logo and its buttons.
local hint
local function loadHint()
  if hint ~= nil then return hint end
  local ok, made = pcall(function()
    local dir = "assets/slotshelf/"
    return {
      l2 = love.graphics.newImage(dir .. "buttonlegend_square_l2.png"),
      r2 = love.graphics.newImage(dir .. "buttonlegend_square_r2.png"),
      font = love.graphics.newFont(dir .. "label.ttf", 14),
    }
  end)
  hint = ok and made or false
  return hint
end

function LauncherStyle.drawHint()
  local h = loadHint()
  if not h then return end
  local w, sh = love.graphics.getDimensions()
  local s = math.max(1, math.min(w / 640, sh / 480))
  local icon, gap = 26 * s, 6 * s
  local font = h.font
  local plus, label = "+", "SHELF"
  local fs = s -- the font is 14px at 640x480; scale it with the window
  local total = icon + gap + font:getWidth(plus) * fs + gap + icon + gap * 2
    + font:getWidth(label) * fs
  local x = math.floor((w - total) / 2)
  local y = math.floor(18 * s)
  love.graphics.push("all")
  love.graphics.origin()
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", x - 8 * s, y - 4 * s, total + 16 * s, icon + 8 * s, 8 * s, 8 * s)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(h.l2, x, y, 0, icon / h.l2:getWidth(), icon / h.l2:getHeight())
  x = x + icon + gap
  love.graphics.setFont(font)
  local ty = y + (icon - font:getHeight() * fs) / 2
  love.graphics.print(plus, x, ty, 0, fs, fs)
  x = x + font:getWidth(plus) * fs + gap
  love.graphics.draw(h.r2, x, y, 0, icon / h.r2:getWidth(), icon / h.r2:getHeight())
  x = x + icon + gap * 2
  love.graphics.print(label, x, ty, 0, fs, fs)
  love.graphics.pop()
end

return LauncherStyle
