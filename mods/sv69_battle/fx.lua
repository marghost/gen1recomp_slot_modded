-- SPDX-License-Identifier: GPL-3.0-or-later
-- SV69 3D Battles: coloured voxel effects for moves.
--
-- When a move is used, small shaded cubes in the move's type colour:
--   damaging move: a trail of cubes flies from the attacker to the target
--                  and bursts into a shower that falls and fades
--   status move:   a ring of cubes rises around the target, or around the
--                  user for a move that raises its own stats / heals it
-- Cubes are drawn straight on the screen as three shaded faces (lit top,
-- front, dark side), at most a few dozen at a time and only while an effect
-- runs: no meshes, no shaders, no canvases.

local Fx = {}

-- { main, light } per Gen 1 type
local COLORS = {
  NORMAL = { { 0.80, 0.80, 0.86 }, { 1.00, 1.00, 1.00 } },
  FIGHTING = { { 0.82, 0.24, 0.14 }, { 1.00, 0.58, 0.38 } },
  FLYING = { { 0.62, 0.74, 1.00 }, { 0.92, 0.96, 1.00 } },
  POISON = { { 0.62, 0.26, 0.80 }, { 0.86, 0.56, 0.96 } },
  GROUND = { { 0.82, 0.62, 0.30 }, { 0.95, 0.82, 0.52 } },
  ROCK = { { 0.62, 0.52, 0.32 }, { 0.82, 0.74, 0.52 } },
  BIRD = { { 0.80, 0.80, 0.86 }, { 1.00, 1.00, 1.00 } },
  BUG = { { 0.58, 0.76, 0.14 }, { 0.82, 0.94, 0.36 } },
  GHOST = { { 0.42, 0.32, 0.70 }, { 0.70, 0.60, 0.95 } },
  FIRE = { { 1.00, 0.45, 0.08 }, { 1.00, 0.86, 0.22 } },
  WATER = { { 0.22, 0.52, 1.00 }, { 0.62, 0.86, 1.00 } },
  GRASS = { { 0.28, 0.78, 0.22 }, { 0.66, 0.96, 0.36 } },
  ELECTRIC = { { 1.00, 0.86, 0.10 }, { 1.00, 1.00, 0.62 } },
  PSYCHIC_TYPE = { { 1.00, 0.34, 0.62 }, { 1.00, 0.72, 0.86 } },
  ICE = { { 0.56, 0.92, 1.00 }, { 1.00, 1.00, 1.00 } },
  DRAGON = { { 0.44, 0.30, 0.95 }, { 0.76, 0.62, 1.00 } },
}
Fx.COLORS = COLORS

-- status moves that act on the user (stat ups, healing, screens...)
local SELF = { "UP", "HEAL", "SUBSTITUTE", "LIGHT_SCREEN", "REFLECT",
               "FOCUS_ENERGY", "MIST", "CONVERSION", "HAZE", "TRANSFORM",
               "BIDE", "REST", "SPLASH", "TELEPORT", "MIMIC", "METRONOME" }

-- what a move shows: "hit" or "status", and whether it stays on the user
function Fx.kindOf(move)
  if type(move) ~= "table" then return nil end
  if (tonumber(move.power) or 0) > 0 then return "hit", false end
  local effect = tostring(move.effect or "")
  for _, word in ipairs(SELF) do
    if effect:find(word, 1, true) then return "status", true end
  end
  return "status", false
end

local TRAIL_N, TRAIL_TIME, TRAIL_GAP = 9, 0.32, 0.025
local BURST_N, BURST_TIME = 18, 0.62
local RING_N, RING_TIME = 16, 0.9
-- every size and speed below is in Game Boy pixels; `unit` is screen px per
-- GB px (3 on the RG35XXSP's 640x480)
local GRAVITY = 190

local effects = {}
local rnd = love.math and love.math.random or math.random

local function shade(c, k)
  return math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k)
end

-- one cube of size s centred at x, y
local function cube(x, y, s, c, a)
  local g = love.graphics
  local h = s / 2
  local d = s * 0.42           -- depth offset (up-right)
  local r, gg, b = shade(c, 1.12)
  g.setColor(r, gg, b, a)      -- top
  g.polygon("fill", x - h, y - h, x - h + d, y - h - d, x + h + d, y - h - d, x + h, y - h)
  r, gg, b = shade(c, 0.66)
  g.setColor(r, gg, b, a)      -- right side
  g.polygon("fill", x + h, y - h, x + h + d, y - h - d, x + h + d, y + h - d, x + h, y + h)
  r, gg, b = shade(c, 0.9)
  g.setColor(r, gg, b, a)      -- front
  g.rectangle("fill", x - h, y - h, s, s)
  -- a thin dark edge so pale cubes still read over pale bodies
  r, gg, b = shade(c, 0.32)
  g.setColor(r, gg, b, a * 0.9)
  g.setLineWidth(math.max(1, s / 8))
  g.polygon("line", x - h, y + h, x - h, y - h, x - h + d, y - h - d,
    x + h + d, y - h - d, x + h + d, y + h - d, x + h, y + h)
end

-- Start an effect.  from / to: { x, y } screen points (the mons' middles),
-- typeName: the move's type, kind: "hit" | "status", onSelf: status on user
function Fx.start(kind, onSelf, typeName, from, to, now, unit)
  -- typeName: a type, or a { main, light } colour pair
  local col = type(typeName) == "table" and typeName or COLORS[typeName] or COLORS.NORMAL
  local e = { kind = kind, t0 = now, col = col, unit = unit or 1, parts = {} }
  if kind == "hit" then
    e.from, e.to = from, to
    e.burst = nil
  else
    e.at = onSelf and from or to
    for i = 1, RING_N do
      e.parts[i] = {
        a = (i / RING_N) * 2 * math.pi,
        r = (11 + rnd() * 6) * e.unit,
        delay = rnd() * 0.25,
        rise = (16 + rnd() * 12) * e.unit,
        s = (2.8 + rnd() * 1.4) * e.unit,
        c = (i % 3 == 0) and col[2] or col[1],
      }
    end
  end
  effects[#effects + 1] = e
end

local function drawHit(e, t)
  local u = e.unit
  local fx, fy, tx, ty = e.from[1], e.from[2], e.to[1], e.to[2]
  local arc = -math.abs(tx - fx) * 0.18
  -- trail
  for i = 0, TRAIL_N - 1 do
    local p = (t - i * TRAIL_GAP) / TRAIL_TIME
    if p >= 0 and p <= 1 then
      local x = fx + (tx - fx) * p
      local y = fy + (ty - fy) * p + arc * 4 * p * (1 - p)
      local s = (4 - i * 0.3) * u
      cube(x, y, s, (i % 2 == 0) and e.col[1] or e.col[2], 1 - i / TRAIL_N * 0.5)
    end
  end
  -- burst once the head lands
  local tb = t - TRAIL_TIME
  if tb >= 0 then
    if not e.burst then
      e.burst = {}
      for i = 1, BURST_N do
        local ang = rnd() * 2 * math.pi
        local sp = (22 + rnd() * 38) * u
        e.burst[i] = {
          vx = math.cos(ang) * sp, vy = math.sin(ang) * sp - 34 * u,
          s = (2 + rnd() * 2) * u, c = (i % 3 == 0) and e.col[2] or e.col[1],
        }
      end
    end
    if tb <= BURST_TIME then
      local a = 1 - (tb / BURST_TIME) ^ 2
      for _, p in ipairs(e.burst) do
        local x = tx + p.vx * tb
        local y = ty + p.vy * tb + 0.5 * GRAVITY * u * tb * tb
        cube(x, y, p.s * (1 - 0.4 * tb / BURST_TIME), p.c, a)
      end
    end
  end
  return t < TRAIL_TIME + BURST_TIME + TRAIL_N * TRAIL_GAP
end

local function drawStatus(e, t)
  local cx, cy = e.at[1], e.at[2]
  local alive = false
  for _, p in ipairs(e.parts) do
    local q = (t - p.delay) / RING_TIME
    if q < 1 then alive = true end
    if q >= 0 and q <= 1 then
      local ang = p.a + q * 2.4
      local x = cx + math.cos(ang) * p.r
      local y = cy + math.sin(ang) * p.r * 0.35 + 8 * e.unit - p.rise * q
      local a = q < 0.2 and q / 0.2 or 1 - (q - 0.2) / 0.8
      cube(x, y, p.s, p.c, a)
    end
  end
  return alive or t < 0.3
end

function Fx.active()
  return #effects > 0
end

function Fx.clear()
  effects = {}
end

-- draw every running effect (screen space) and drop the finished ones
function Fx.draw(now)
  if #effects == 0 then return end
  local g = love.graphics
  g.push("all")
  g.origin()
  g.setShader()
  g.setScissor()
  g.setBlendMode("alpha")
  local keep = {}
  for _, e in ipairs(effects) do
    local t = now - e.t0
    local alive
    if e.kind == "hit" then alive = drawHit(e, t) else alive = drawStatus(e, t) end
    if alive then keep[#keep + 1] = e end
  end
  effects = keep
  g.pop()
end

-- one shaded cube, for other parts of the mod (GB-pixel or screen space)
Fx.cube = cube

return Fx
