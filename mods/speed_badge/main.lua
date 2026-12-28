-- SPDX-License-Identifier: GPL-3.0-or-later
-- Fast-Forward Badge (folder speed_badge): a small "x3" box in the top-right
-- corner while the game runs faster or slower than normal. Hidden at normal
-- speed, or always with START > OPTION > FAST-FWD BADGE > BADGE: OFF.

local STALE_SECONDS = 0.5

return function(mod)
  mod.options:define({
    { key = "show", type = "toggle", label = "BADGE", default = true },
  })
  require("src.shelf.ModSection").add(mod, "FAST-FWD BADGE")

  local speed, seenAt = 1, 0

  mod.hooks:wrap("core.logic_speed", function(next, game)
    local value = next(game)
    speed = tonumber(value) or 1
    seenAt = love.timer.getTime()
    return value
  end)

  local function label(v)
    if v == math.floor(v) then return "x" .. tostring(v) end
    return "x" .. string.format("%g", v)
  end

  mod.hooks:wrap("render.hud", function(next, game, vp)
    next(game, vp)
    if mod.options:get("show") == false then return end
    if speed == 1 or love.timer.getTime() - seenAt > STALE_SECONDS then return end
    local g = love.graphics
    local scale = math.max(1, math.floor((vp.scale or 1) / 2))
    local font = g.getFont()
    local text = label(speed)
    local w = font:getWidth(text) * scale + 10 * scale
    local h = font:getHeight() * scale + 6 * scale
    local x = (vp.width or g.getWidth()) - w - 6 * scale
    local y = 6 * scale
    g.push("all")
    g.setColor(0, 0, 0, 0.75)
    g.rectangle("fill", x, y, w, h)
    g.setColor(1, 1, 1, 1)
    g.print(text, x + 5 * scale, y + 3 * scale, 0, scale, scale)
    g.pop()
  end)
end
