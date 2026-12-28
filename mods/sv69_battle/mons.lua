-- SPDX-License-Identifier: GPL-3.0-or-later
-- SV69 3D Battles: puffy voxel Pokemon, built from the battle pic itself.
--
-- Every opaque pixel of the pic becomes a column of voxels, thicker towards
-- the middle of the body (distance to the outline) and thin at the edges, so
-- the mon reads as a rounded figure rather than a flat card.  The colours are
-- the pic's own (whatever palette the game uses), and each face direction
-- gets a fixed shade (lit from the upper right), baked into the vertex
-- colours: no lights, no textures, one tiny shader.
--
-- A model is built once per pic (cached by image) and drawn with a fixed
-- turn and a slight look from above, so its depth shows.  Cost: one small
-- mesh per mon (front/back faces merged into runs), drawn into a window
-- canvas with a depth buffer.

local Mons = {}

local CUT = 0.5           -- alpha above this is body
local PUFF = 1.5          -- half-depth grows with sqrt(distance to outline)
local MAX_HALF = 7        -- thickest half-depth, voxels
local ZSCALE = 1 / 256    -- model depth (pixels) to depth-buffer units

-- face shades: light from the upper right, a little from the front
local SHADE = { front = 1.0, back = 0.62, top = 1.0, bottom = 0.55,
                left = 0.74, right = 0.88 }
local TOP_LIFT = 1.10     -- top faces a touch brighter than the front

-- the turn each side is shown with (radians): the foe turned a little
-- towards the player, the player's mon a little towards the foe, both seen
-- slightly from above
Mons.POSE = {
  enemy = { yaw = -0.42, pitch = 0.22 },
  player = { yaw = 0.38, pitch = 0.22 },
}

local FORMAT = {
  { "VertexPosition", "float", 3 },
  { "VertexColor", "byte", 4 },
}

local SHADER = [[
uniform vec3 r0;
uniform vec3 r1;
uniform vec3 r2;
uniform float zscale;
#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 v) {
  vec3 m = vec3(dot(r0, v.xyz), dot(r1, v.xyz), dot(r2, v.xyz));
  vec4 p = transform_projection * vec4(m.xy, 0.0, 1.0);
  p.z = clamp(-m.z * zscale, -1.0, 1.0) * p.w;
  return p;
}
#endif
#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  return color;
}
#endif
]]

local shader = nil
function Mons.shader()
  if shader == nil then
    local ok, made = pcall(love.graphics.newShader, SHADER)
    shader = ok and made or false
    if not ok then Mons.shaderError = tostring(made) end
  end
  return shader or nil
end

-- the real draw, taken at load: the battle wrappers swap love.graphics.draw
-- for a catcher while the engine draws its pics
local realDraw = love.graphics.draw

local function readPixels(img, qx, qy, qw, qh)
  local g = love.graphics
  local c = g.newCanvas(qw, qh, { dpiscale = 1 })
  g.push("all")
  g.setCanvas(c)
  g.origin()
  g.clear(0, 0, 0, 0)
  g.setShader()
  g.setBlendMode("replace", "premultiplied")
  g.setColor(1, 1, 1, 1)
  local quad = g.newQuad(qx, qy, qw, qh, img:getDimensions())
  realDraw(img, quad, 0, 0)
  g.pop()
  local data = c:newImageData()
  c:release()
  return data
end

-- build the mesh for one pic region; returns { mesh, fx, fy } or nil
local function build(img, qx, qy, qw, qh)
  local data = readPixels(img, qx, qy, qw, qh)
  local w, h = qw, qh
  local solid, col = {}, {}
  -- solid pixels and their colours, and the rows / columns that hold any
  local rows, cols = {}, {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local r, g, b, a = data:getPixel(x, y)
      if a > CUT then
        local k = y * w + x
        solid[k] = true
        col[k] = { r, g, b }
        rows[#rows + 1] = y
        cols[#cols + 1] = x
      end
    end
  end
  local x0, x1 = math.huge, -1
  for _, x in ipairs(cols) do x0, x1 = math.min(x0, x), math.max(x1, x) end
  local y0, y1 = rows[1] or h, rows[#rows] or -1
  if x1 < x0 then return nil end
  local function isSolid(x, y)
    return x >= 0 and y >= 0 and x < w and y < h and solid[y * w + x] == true
  end

  -- distance (4-neighbour steps) from each body pixel to the outline
  local dist, queue, head = {}, {}, 1
  for y = y0, y1 do
    for x = x0, x1 do
      local k = y * w + x
      if solid[k] and not (isSolid(x - 1, y) and isSolid(x + 1, y)
                           and isSolid(x, y - 1) and isSolid(x, y + 1)) then
        dist[k] = 1
        queue[#queue + 1] = k
      end
    end
  end
  while head <= #queue do
    local k = queue[head]
    head = head + 1
    local x, y = k % w, math.floor(k / w)
    local d = dist[k] + 1
    for _, n in ipairs({ { x - 1, y }, { x + 1, y }, { x, y - 1 }, { x, y + 1 } }) do
      if isSolid(n[1], n[2]) then
        local nk = n[2] * w + n[1]
        if not dist[nk] then
          dist[nk] = d
          queue[#queue + 1] = nk
        end
      end
    end
  end
  local half = {}
  for k, d in pairs(dist) do
    half[k] = math.min(MAX_HALF, math.floor(0.5 + PUFF * math.sqrt(d)))
  end
  local function halfAt(x, y)
    if not isSolid(x, y) then return 0 end
    return half[y * w + x]
  end

  -- feet: bottom centre of the ink, the pivot the model stands on
  local fx, fy = (x0 + x1 + 1) / 2, y1 + 1
  local verts, n = {}, 0
  local function quad(ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, c, s)
    local r = math.min(1, c[1] * s)
    local g = math.min(1, c[2] * s)
    local b = math.min(1, c[3] * s)
    local p = { { ax, ay, az }, { bx, by, bz }, { cx, cy, cz },
                { ax, ay, az }, { cx, cy, cz }, { dx, dy, dz } }
    for i = 1, 6 do
      n = n + 1
      local q = p[i]
      verts[n] = { q[1] - fx, q[2] - fy, q[3], r, g, b, 1 }
    end
  end
  local function same(a, b)
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
  end

  for y = y0, y1 do
    -- front and back faces: runs of equal colour and depth merged
    local x = x0
    while x <= x1 do
      local k = y * w + x
      if solid[k] then
        local z, c = half[k], col[k]
        local e = x + 1
        while e <= x1 do
          local ek = y * w + e
          if not (solid[ek] and half[ek] == z and same(col[ek], c)) then break end
          e = e + 1
        end
        quad(x, y, z, e, y, z, e, y + 1, z, x, y + 1, z, c, SHADE.front)
        quad(e, y, -z, x, y, -z, x, y + 1, -z, e, y + 1, -z, c, SHADE.back)
        x = e
      else
        x = x + 1
      end
    end
    -- sides: where a column stands deeper than its neighbour
    for xx = x0, x1 do
      local k = y * w + xx
      if solid[k] then
        local z, c = half[k], col[k]
        local nz = halfAt(xx, y - 1)            -- top
        if nz < z then
          quad(xx, y, -z, xx + 1, y, -z, xx + 1, y, -nz, xx, y, -nz, c, SHADE.top * TOP_LIFT)
          quad(xx, y, nz, xx + 1, y, nz, xx + 1, y, z, xx, y, z, c, SHADE.top * TOP_LIFT)
        end
        nz = halfAt(xx, y + 1)                  -- bottom
        if nz < z then
          quad(xx, y + 1, nz, xx + 1, y + 1, nz, xx + 1, y + 1, z, xx, y + 1, z, c, SHADE.bottom)
          quad(xx, y + 1, -z, xx + 1, y + 1, -z, xx + 1, y + 1, -nz, xx, y + 1, -nz, c, SHADE.bottom)
        end
        nz = halfAt(xx - 1, y)                  -- left
        if nz < z then
          quad(xx, y, nz, xx, y, z, xx, y + 1, z, xx, y + 1, nz, c, SHADE.left)
          quad(xx, y, -z, xx, y, -nz, xx, y + 1, -nz, xx, y + 1, -z, c, SHADE.left)
        end
        nz = halfAt(xx + 1, y)                  -- right
        if nz < z then
          quad(xx + 1, y, z, xx + 1, y, nz, xx + 1, y + 1, nz, xx + 1, y + 1, z, c, SHADE.right)
          quad(xx + 1, y, -nz, xx + 1, y, -z, xx + 1, y + 1, -z, xx + 1, y + 1, -nz, c, SHADE.right)
        end
      end
    end
  end
  if n == 0 then return nil end
  local mesh = love.graphics.newMesh(FORMAT, verts, "triangles", "static")
  return { mesh = mesh, fx = fx, fy = fy, h = y1 + 1 - y0, quads = n / 6 }
end

-- cache: image -> viewport key -> model (false when it could not be built)
local cache = setmetatable({}, { __mode = "k" })

function Mons.model(img, qx, qy, qw, qh)
  local row = cache[img]
  if not row then
    row = {}
    cache[img] = row
  end
  local key = qx .. "," .. qy .. "," .. qw .. "," .. qh
  local hit = row[key]
  if hit == nil then
    local t0 = love.timer.getTime()
    local ok, made = pcall(build, img, qx, qy, qw, qh)
    Mons.builds = Mons.builds or {}
    Mons.builds[#Mons.builds + 1] = string.format("%dx%d %.1f ms %d quads",
      qw, qh, (love.timer.getTime() - t0) * 1000, ok and made and made.quads or 0)
    if not ok then Mons.buildError = tostring(made) end
    hit = ok and made or false
    row[key] = hit
  end
  return hit or nil
end

-- the rotation rows for a pose: yaw about the vertical, then the look from
-- above (top faces tilt towards the viewer, the near side drops)
local function rows(pose)
  local c, s = math.cos(pose.yaw), math.sin(pose.yaw)
  local cp, sp = math.cos(pose.pitch), math.sin(pose.pitch)
  return { c, 0, s }, { -sp * s, cp, sp * c }, { -cp * s, -sp, cp * c }
end

-- Draw a list of placed mons into `canvas` (window-sized, cleared here).
-- Each item: { model, side, x, y, sx, sy, yaw, clip } with x, y the screen
-- point the feet stand on, sx, sy screen pixels per pic pixel, yaw an extra
-- turn (radians, motion) and clip an optional screen rect {x, y, w, h}.
local depthOk = true
function Mons.draw(canvas, items)
  local sh = Mons.shader()
  if not sh then return false end
  local g = love.graphics
  g.push("all")
  local ok, err = pcall(function()
    g.setCanvas({ canvas, depth = true })
    g.origin()
    g.clear(0, 0, 0, 0)
    g.setDepthMode("lequal", true)
    g.setShader(sh)
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
    sh:send("zscale", ZSCALE)
    for _, it in ipairs(items) do
      local base = Mons.POSE[it.side] or Mons.POSE.enemy
      local pose = { yaw = base.yaw + (it.yaw or 0), pitch = base.pitch }
      local a, b, c = rows(pose)
      local cl = it.clip
      if cl then
        g.setScissor(cl[1], cl[2], math.max(0, cl[3]), math.max(0, cl[4]))
      else
        g.setScissor()
      end
      sh:send("r0", a)
      sh:send("r1", b)
      sh:send("r2", c)
      g.push()
      g.translate(it.x, it.y)
      g.scale(it.sx, it.sy)
      g.draw(it.model.mesh)
      g.pop()
    end
  end)
  g.pop()
  if not ok then
    depthOk = false
    Mons.drawError = tostring(err)
    return false
  end
  return true
end

return Mons
