-- SPDX-License-Identifier: GPL-3.0-or-later
-- Screenshots, written for gen1recomp_slot_modded.
-- SELECT + X while a game runs (F12 on a keyboard) saves a picture of the
-- whole screen, exactly as shown (bezel, 3D battle, FPS / battery strip).
-- X and Y are both taken: slot maps the pad by position, so the RG35XXSP's
-- X may arrive as SDL "y" (the same reason A / B arrive swapped).  Neither
-- button does anything in the games.  SELECT itself still reaches the game,
-- as with quick_state's SELECT + R2.
--
-- Where: POKEPORT_SCREENSHOT_DIR (ports/rg35xxsp-slot/Gen1recomp.sh sets it
-- under slot to <card>/Screenshots/PORTS/Gen1recomp, next to slot's own
-- screenshots), else the save folder's screenshots/.  File names follow
-- slot's: YYYY-MM-DD_HH-MM-SS-mmm.png.
-- A toast says SCREENSHOT SAVED; it is drawn from the next frame on, so it
-- never shows in the picture.  main.lua calls the functions below from its
-- marked "marghost fork" lines.

local Screenshot = {}

local TOAST_SECONDS = 1.5
local TAKE_BUTTONS = { x = true, y = true }

local selectHeld = false
local swallow = {}
local busy = false
local toast, toastUntil = nil, 0
local lastPath = nil

local function folder()
  local dir = os.getenv("POKEPORT_SCREENSHOT_DIR")
  if dir and dir ~= "" then return dir end
  return love.filesystem.getSaveDirectory() .. "/screenshots"
end

-- slot's shot_stamp: local date and time plus milliseconds
function Screenshot.stamp()
  local ms = math.floor((love.timer.getTime() % 1) * 1000)
  return os.date("%Y-%m-%d_%H-%M-%S") .. string.format("-%03d", ms)
end

local function say(text)
  toast, toastUntil = text, love.timer.getTime() + TOAST_SECONDS
end

local function done(path, ok, err)
  busy = false
  if ok then
    lastPath = path
    say("SCREENSHOT SAVED")
    print("screenshot: saved " .. path)
  else
    say("SCREENSHOT FAILED")
    print("screenshot: failed " .. tostring(path) .. ": " .. tostring(err))
  end
end

-- asks LÖVE for the finished frame; true when a picture was asked for
function Screenshot.take()
  if busy then return false end
  local dir = folder()
  local ok = os.execute(string.format("mkdir -p '%s'", dir:gsub("'", "'\\''")))
  if ok ~= 0 and ok ~= true then
    done(dir, false, "cannot make the folder")
    return false
  end
  local path = dir .. "/" .. Screenshot.stamp() .. ".png"
  busy = true
  toast = nil -- an old toast must not show in the new picture
  love.graphics.captureScreenshot(function(imagedata)
    local wrote, err = pcall(function()
      local png = imagedata:encode("png")
      local f, openErr = io.open(path, "wb")
      if not f then error(openErr or "cannot open the file") end
      f:write(png:getString())
      f:close()
    end)
    done(path, wrote, err)
  end)
  return true
end

-- the path of the last picture saved (for tests)
function Screenshot.last() return lastPath end
function Screenshot.busy() return busy end

-- SELECT down right now: asked of the pad itself when it can tell (a SELECT
-- released on the shelf is never seen here), else the last press / release
local function selectDown(joystick)
  if joystick and joystick.isGamepadDown then
    local ok, down = pcall(joystick.isGamepadDown, joystick, "back")
    if ok then return down end
  end
  return selectHeld
end

-- true when the press was a screenshot and must not reach the game.
-- paused: the MENU pause menu is open (no pictures then)
function Screenshot.padPressed(joystick, button, paused)
  if button == "back" then
    selectHeld = true
    return false
  end
  if TAKE_BUTTONS[button] and not paused and selectDown(joystick) then
    swallow[button] = true
    Screenshot.take()
    return true
  end
  return false
end

function Screenshot.padReleased(button)
  if button == "back" then
    selectHeld = false
    return false
  end
  if swallow[button] then
    swallow[button] = nil
    return true
  end
  return false
end

function Screenshot.keyPressed(key, paused)
  if key == "f12" and not paused then
    Screenshot.take()
    return true
  end
  return false
end

-- the toast, quick_state's look, at the top middle of the window
function Screenshot.draw()
  if not toast then return end
  if love.timer.getTime() > toastUntil then
    toast = nil
    return
  end
  local g = love.graphics
  local scale = math.max(1, math.floor(math.min(g.getWidth() / 320, g.getHeight() / 240)))
  local font = g.getFont()
  local w = font:getWidth(toast) * scale + 12 * scale
  local h = font:getHeight() * scale + 8 * scale
  local x = math.floor((g.getWidth() - w) / 2)
  local y = 6 * scale
  g.push("all")
  g.origin()
  g.setColor(0, 0, 0, 0.75)
  g.rectangle("fill", x, y, w, h)
  g.setColor(1, 1, 1, 1)
  g.print(toast, x + 6 * scale, y + 4 * scale, 0, scale, scale)
  g.pop()
end

return Screenshot
