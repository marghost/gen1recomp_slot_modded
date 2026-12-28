-- SPDX-License-Identifier: GPL-3.0-or-later
-- Battery and Bezel (folder gbc_frame), written for gen1recomp_slot_modded.
-- While a game runs (Gen 1, Gen 2 and Gen 3):
--   * a Game Boy Color bezel around the 160x144 picture.  The art is slot's
--     own GBC bezel for a 640x480 screen with the picture at 3x (slot,
--     GPL-3, https://github.com/slot-cfw/slot, assets/bezel_gbc_integer_4x3.png);
--     its window is exactly 480x432 at (80, 24), so it is scaled with the
--     game's scale and centred on the picture.  Anything outside the art is
--     filled with its background colour.
--     In a Gen 3 (GBA) game the bezel is slot's own AGS-102 (GBA SP) frame
--     instead, read from the card where slot keeps it, with the picture
--     full width at the top as slot shows it (src/shelf/SpFrame.lua).
--   * the battery level in the bottom-right corner (mod.device:powerInfo).
--   * an FPS counter in the bottom-left corner (love.timer.getFPS).
-- Each has a switch in the mod's options (START > OPTION > BATTERY AND BEZEL,
-- or MODS); the battery starts ON, the FPS counter and the
-- bezel start OFF and the pause menu's BEZEL row flips it.  The battery and
-- FPS sit on a see-through black box, so they read over the game too.
-- Drawn from render.hud: over the finished frame, below the other mods' HUD
-- (the bezel is drawn before next) and below the pause menu.

local ART_W, ART_H = 640, 480        -- bezel art size
local WIN_X, WIN_Y = 80, 24          -- where the 3x picture sits in the art
local ART_SCALE = 3                  -- game scale the art is drawn for
local BG = { 29 / 255, 28 / 255, 27 / 255 }
local INK = { 0.80, 0.80, 0.78 }
local LOW = { 0.95, 0.35, 0.30 }
local CHARGE = { 0.45, 0.85, 0.40 }
local BATTERY_POLL = 10              -- seconds between battery reads
local LOW_PERCENT = 15
local BOX = { 0, 0, 0, 0.55 }        -- see-through black behind the readouts
local PAD = 3                        -- box padding, in readout pixels

return function(mod)
  mod.options:define({
    { key = "battery", type = "toggle", label = "BATTERY LEVEL", default = true },
    { key = "fps", type = "toggle", label = "FPS COUNTER", default = false },
    { key = "bezel", type = "toggle", label = "GBC BEZEL", default = false },
  })
  -- START > OPTION > BATTERY AND BEZEL: the same rows
  require("src.shelf.ModSection").add(mod, "BATTERY AND BEZEL")

  local art
  local power = { at = -math.huge }

  -- get falls back to the row default when nothing is stored
  local function on(key)
    return mod.options:get(key) == true
  end

  local function box(x, y, w, h, k)
    local g = love.graphics
    g.setColor(BOX)
    g.rectangle("fill", x - PAD * k, y - PAD * k, w + 2 * PAD * k, h + 2 * PAD * k,
      2 * k, 2 * k)
  end

  local function readPower()
    local now = love.timer.getTime()
    if now - power.at < BATTERY_POLL then return power end
    power.at = now
    local ok, state, percent = pcall(mod.device.powerInfo, mod.device)
    if ok then power.state, power.percent = state, percent end
    return power
  end

  local SpFrame = mod.generation == 3 and require("src.shelf.SpFrame") or nil

  -- Gen 3: slot's SP frame over the whole screen (the picture is already
  -- at the top, SpFrame.fit); nothing when slot's picture is not there
  local function drawSp(vp)
    local img = SpFrame.image()
    if not img then return end
    local g = love.graphics
    local ww, wh = vp.width or g.getWidth(), vp.height or g.getHeight()
    g.setColor(1, 1, 1, 1)
    g.draw(img, 0, 0, 0, ww / img:getWidth(), wh / img:getHeight())
  end

  local function drawBezel(vp)
    if not art then
      local ok, img = pcall(mod.assets.image, mod.assets, "img/bezel_gbc.png")
      if not ok then
        mod.log:error("bezel art: %s", tostring(img))
        art = false
        return
      end
      art = img
    end
    if art == false then return end
    local g = love.graphics
    local ww, wh = vp.width or g.getWidth(), vp.height or g.getHeight()
    local s = (vp.scale or ART_SCALE) / ART_SCALE
    local cx = (vp.gameX or 0) + (vp.gameWidth or ww) / 2
    local cy = (vp.gameY or 0) + (vp.gameHeight or wh) / 2
    local x = math.floor(cx - (WIN_X + 240) * s + 0.5)
    local y = math.floor(cy - (WIN_Y + 216) * s + 0.5)
    local w, h = ART_W * s, ART_H * s
    g.setColor(BG[1], BG[2], BG[3], 1)
    if x > 0 then g.rectangle("fill", 0, 0, x, wh) end
    if x + w < ww then g.rectangle("fill", x + w, 0, ww - x - w, wh) end
    if y > 0 then g.rectangle("fill", 0, 0, ww, y) end
    if y + h < wh then g.rectangle("fill", 0, y + h, ww, wh - y - h) end
    g.setColor(1, 1, 1, 1)
    g.draw(art, x, y, 0, s, s)
  end

  -- a small battery: outline, nub, fill bar; a bolt-coloured fill while
  -- charging; red at LOW_PERCENT and below
  local function drawBattery(vp, k, font)
    local p = readPower()
    local percent = tonumber(p.percent)
    if not percent then return end
    local g = love.graphics
    local ww, wh = vp.width or g.getWidth(), vp.height or g.getHeight()
    local charging = p.state == "charging" or p.state == "charged"
    local colour = charging and CHARGE or (percent <= LOW_PERCENT and LOW or INK)
    local text = ("%d%%"):format(math.floor(percent + 0.5))
    local th = font:getHeight() * k
    local tw = font:getWidth(text) * k
    local bw, bh, nub = 18 * k, 9 * k, 2 * k
    local margin = (4 + PAD) * k
    local x = ww - margin - tw
    local y = wh - margin - th
    local bx = x - 4 * k - nub - bw
    local by = math.floor(y + (th - bh) / 2)
    box(bx, y, x + tw - bx, th, k)
    g.setColor(colour[1], colour[2], colour[3], 1)
    g.print(text, x, y, 0, k, k)
    g.setLineWidth(k)
    g.rectangle("line", bx + k / 2, by + k / 2, bw - k, bh - k)
    g.rectangle("fill", bx + bw, by + bh / 2 - 2 * k, nub, 4 * k)
    local inner = bw - 4 * k
    local fill = math.max(k, math.floor(inner * math.min(100, math.max(0, percent)) / 100))
    g.rectangle("fill", bx + 2 * k, by + 2 * k, fill, bh - 4 * k)
  end

  local function drawFps(vp, k, font)
    local g = love.graphics
    local wh = vp.height or g.getHeight()
    local text = ("%d FPS"):format(love.timer.getFPS())
    local margin = (4 + PAD) * k
    local th = font:getHeight() * k
    local y = wh - margin - th
    box(margin, y, font:getWidth(text) * k, th, k)
    g.setColor(INK[1], INK[2], INK[3], 1)
    g.print(text, margin, y, 0, k, k)
  end

  mod.hooks:wrap("render.hud", function(next, game, vp)
    local g = love.graphics
    g.push("all")
    local bezel = on("bezel")
    if SpFrame then SpFrame.setWanted(bezel) end
    if bezel then
      local ok, err = pcall(SpFrame and drawSp or drawBezel, vp)
      if not ok then mod.log:error("bezel: %s", tostring(err)) end
    end
    g.pop()
    next(game, vp)
    local battery, fps = on("battery"), on("fps")
    if not (battery or fps) then return end
    g.push("all")
    local k = math.max(1, math.floor((vp.scale or 1) / (SpFrame and 2 or 3)))
    local font = g.getFont()
    if battery then pcall(drawBattery, vp, k, font) end
    if fps then pcall(drawFps, vp, k, font) end
    g.pop()
  end)
end
