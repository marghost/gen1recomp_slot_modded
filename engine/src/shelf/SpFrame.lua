-- SPDX-License-Identifier: GPL-3.0-or-later
-- The AGS-102 (Game Boy Advance SP) frame for Gen 3 games, written for
-- gen1recomp_slot_modded.
-- slot draws GBA games with its own SP bezel: the picture fills the top of
-- the 640x480 screen (640x427) and a black strip with the SP's name sits
-- under it.  With the gbc_frame mod's BEZEL on in a Gen 3 game, this does the
-- same in gen1recomp:
--   * SpFrame.fit() gives src/core/game3/display.lua the picture's place:
--     the full width, at the top (a marked line in Display.fit).
--   * SpFrame.image() is slot's own bezel picture, read from the card where
--     slot keeps it ($SLOT_ROOT/System/bezels/640x480.png), never copied:
--     it carries the SP's logo, so it stays out of this repo and its
--     releases.  POKEPORT_SP_BEZEL=<png> points elsewhere (PC tests).
-- gbc_frame calls SpFrame.setWanted() each frame and draws the picture.

local SpFrame = {}

local wanted = false
local image, tried = nil, false

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local data = f:read("*a")
  f:close()
  return data
end

local function candidates(w, h)
  local list = {}
  local env = os.getenv("POKEPORT_SP_BEZEL")
  if env and env ~= "" then list[#list + 1] = env end
  local name = ("System/bezels/%dx%d.png"):format(w, h)
  local root = os.getenv("SLOT_ROOT")
  if root and root ~= "" then list[#list + 1] = root .. "/" .. name end
  list[#list + 1] = "/mnt/sdcard/" .. name
  return list
end

-- slot's SP bezel as a LÖVE image, or nil when there is none (not on slot,
-- or a screen that is not 640x480).  Loaded once.
function SpFrame.image()
  if tried then return image end
  tried = true
  local g = love.graphics
  local w, h = g.getDimensions()
  for _, path in ipairs(candidates(w, h)) do
    local data = readFile(path)
    if data then
      local ok, img = pcall(function()
        return g.newImage(love.filesystem.newFileData(data, "sp_bezel.png"))
      end)
      if ok and img then
        img:setFilter("linear", "linear")
        image = img
        print("sp frame: " .. path)
        return image
      end
      print("sp frame: " .. path .. ": " .. tostring(img))
    end
  end
  print("sp frame: no AGS-102 bezel found")
  return nil
end

-- gbc_frame: whether its BEZEL is on (asked every frame)
function SpFrame.setWanted(on) wanted = on == true end

function SpFrame.active()
  return wanted and SpFrame.image() ~= nil
end

-- Display.fit's answer while the frame is on: the picture at the full
-- width of the screen, at its top.  nil = the engine's own fit.
function SpFrame.fit(winW, winH, gameW, gameH)
  if not wanted or not winW or not winH or winW <= 0 or winH <= 0 then return nil end
  if not SpFrame.image() then return nil end
  local s = winW / gameW
  if gameH * s > winH then return nil end
  return s, 0, 0, gameW * s, gameH * s, s
end

return SpFrame
