-- SPDX-License-Identifier: GPL-3.0-or-later
-- SV69 3D Battles, written for gen1recomp_slot_modded.
--
-- With SuperVoxel69 drawing the overworld, a battle's white field is replaced
-- by the 3D map where the player stands, seen from a low camera looking the
-- way the player faces (idea from PotatoVoxel's 3D-BTL; no code copied).
-- The battle itself is untouched: the engine's own pics, HP boxes, move
-- animations and text are drawn on top exactly as before.
--
-- Built to be cheap on a small handheld (RG35XXSP):
--   * no geometry of its own: SuperVoxel69's cached map meshes are reused,
--     through its exported lib and its own camera override (Voxel3D.camera)
--   * STILL (default): the 3D picture is rendered ONCE when the battle opens
--     and copied into one window-sized canvas; every later frame just blits it
--   * DRIFT: re-rendered every frame with a slow camera sway, the same cost
--     as walking around in 3D
-- Anything missing (no SuperVoxel69, VOXEL off, a wide battle layout, a
-- render that fails) gives the normal white battle screen.

local MODE_CHOICES = { { "STILL", "still" }, { "DRIFT", "drift" }, { "OFF", "off" } }

local EYE_FORWARD = 6     -- world px ahead of the player's cell centre
local FOV = 0.95          -- vertical field of view, radians
-- Outdoors the camera is low, so the horizon and sky show; indoors and in
-- caves there is no sky (only the void above the walls), so it is higher and
-- looks down at the floor.
local OUTDOOR = { eye = 18, dist = 96, minDist = 48 }
local INDOOR = { eye = 56, dist = 80, minDist = 32 }
-- The foe stands on the ground DIST world px ahead, and the camera is aimed
-- so that spot lands exactly under the foe's pic slot (its feet: x 124,
-- y 56 on the 160x144 battle screen).  So the pic, its move animations and
-- everything else stay where the engine draws them, standing on the map.
local FOE_X, FOE_Y = 124, 56
local ORBIT = 0.14        -- DRIFT: how far the camera circles the foe, radians
local ORBIT_PERIOD = 16   -- DRIFT: seconds per swing
local SHADOW = { rx = 20, ry = 3.5, alpha = 0.30 }
local WALL = 20           -- ground this much higher, close ahead, is a wall
local LEG_GAP = 6         -- front pics: a see-through area touching the bottom
                          -- row along more than this many pixels is the space
                          -- between legs (background); less is a hole

local DIRS = {
  up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 },
}
local TRY = { -- facing first, then the sides, then behind
  up = { "up", "left", "right", "down" },
  down = { "down", "left", "right", "up" },
  left = { "left", "up", "down", "right" },
  right = { "right", "up", "down", "left" },
}

return function(mod)
  mod.options:define({
    { key = "mode", type = "choice", label = "3D BATTLE", default = "drift",
      choices = MODE_CHOICES },
    { key = "hud", type = "choice", label = "HUD", default = "corners",
      choices = { { "CORNERS", "corners" }, { "CLASSIC", "classic" } } },
    { key = "mons", type = "choice", label = "3D MONS", default = "on",
      choices = { { "ON", "on" }, { "OFF", "off" } } },
    { key = "motion", type = "choice", label = "MON MOTION", default = "on",
      choices = { { "ON", "on" }, { "OFF", "off" } } },
    { key = "sprites", type = "choice", label = "MON SPRITES", default = "firered",
      choices = { { "GAME BOY", "gb" }, { "FIRERED", "firered" } } },
    -- COLOR: the game's own move animations in the move's colours (and
    -- screen-wide ones stretched to the whole screen); GAME BOY: untouched
    { key = "effects", type = "choice", label = "MOVE EFFECTS", default = "color",
      choices = { { "COLOR", "color" }, { "GAME BOY", "off" } } },
  })
  -- START > OPTION > SV69 3D BATTLES: the same rows
  require("src.shelf.ModSection").add(mod, "SV69 3D BATTLES")

  local warned = {}
  local function warn(msg)
    msg = tostring(msg)
    if warned[msg] then return end
    warned[msg] = true
    if mod.log and mod.log.warn then mod.log:warn("%s", msg) end
  end

  local function loadPart(name)
    local src = mod:read(name)
    local chunk = src and load(src, "@" .. tostring(mod.path) .. "/" .. name)
    local ok, part = pcall(chunk or error)
    if not ok then warn("could not load " .. name .. ": " .. tostring(part)) end
    return ok and part or nil
  end
  local Mons = loadPart("mons.lua")
  local Fx = loadPart("fx.lua")

  local function mode()
    local v = mod.options:get("mode")
    if v == "drift" or v == "off" then return v end
    return "still"
  end

  local Pipelines = require("src.render.Pipelines")
  local BattleState = require("src.battle.BattleState")


  -- SuperVoxel69's module namespace (mod.exports.lib), or nil
  local function voxelLib()
    local h = mod.find and mod.find("supervoxel69")
    local lib = h and h.exports and h.exports.lib
    if type(lib) ~= "table" or type(lib.require) ~= "function" then return nil end
    return lib
  end

  -- ------- the shot: one per battle

  local session = nil   -- { battle, cam, canvas, failed, t }

  local function groundAt(V, map, cx, cy)
    local ok, h = pcall(V.require("VoxelScene").groundAt, map, cx, cy)
    return ok and tonumber(h) or 0
  end

  -- Where the camera looks: the facing direction when it has at least
  -- MIN_OPEN open cells ahead, otherwise the direction with the most.  A cell
  -- is open when it is inside the map and not much higher than the player's
  -- own ground (a wall, a ledge up, a building).
  local MIN_OPEN, MAX_OPEN = 3, 6
  local function pickDirection(V, ow, preferOpen)
    local p = ow.player
    local map = ow.map
    local cx, cy = math.floor(p.px / 16 + 0.5), math.floor(p.py / 16 + 0.5)
    local def = map.def or {}
    local cw, ch = (def.width or 0) * 2, (def.height or 0) * 2
    local base = groundAt(V, map, cx, cy)
    local facing = DIRS[p.facing] and p.facing or "down"
    local best, bestOpen = facing, -1
    for _, name in ipairs(TRY[facing]) do
      local d = DIRS[name]
      local open = 0
      for step = 1, MAX_OPEN do
        local x, y = cx + d[1] * step, cy + d[2] * step
        if x < 0 or y < 0 or (cw > 0 and x >= cw) or (ch > 0 and y >= ch)
           or groundAt(V, map, x, y) - base > WALL then
          break
        end
        open = step
      end
      if not preferOpen and name == facing and open >= MIN_OPEN then
        return DIRS[name], base, open
      end
      if open > bestOpen then best, bestOpen = name, open end
    end
    return DIRS[best], base, bestOpen
  end

  local function newCamera(V, ow)
    local p = ow.player
    local okOut, outdoor = pcall(V.require("RuntimeHooks").isOutdoor, ow.map.def)
    outdoor = okOut and outdoor
    -- indoors: the direction with the most open floor
    local d, base, open = pickDirection(V, ow, not outdoor)
    local shape = outdoor and OUTDOOR or INDOOR
    -- never past the open ground found ahead (a wall, a building)
    local dist = math.max(shape.minDist, math.min(shape.dist, ((open or 0) + 1) * 16))
    local x, z = p.px + 8, p.py + 8
    local fx, fz = x + d[1] * dist, z + d[2] * dist
    local fy = groundAt(V, ow.map, math.floor(fx / 16), math.floor(fz / 16))
    return {
      foe = { fx, fy, fz },
      eye0 = { x + d[1] * EYE_FORWARD, base + shape.eye, z + d[2] * EYE_FORWARD },
      yaw = math.atan2(d[2], d[1]),
      pitch = math.atan2(base + shape.eye - fy, dist),
      eye = { 0, 0, 0 }, focus = { 0, 0, 0 }, fov = FOV,
    }
  end

  -- where world point P lands on screen (NDC, y up) for a camera at eye
  -- looking along (yaw, pitch); same lookAt/perspective as Voxel3D
  local function project(eye, yaw, pitch, aspect, P)
    local cp = math.cos(pitch)
    local fx, fy, fz = cp * math.cos(yaw), -math.sin(pitch), cp * math.sin(yaw)
    local rx, rz = -fz, fx
    local rl = math.sqrt(rx * rx + rz * rz)
    rx, rz = rx / rl, rz / rl
    local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy
    local dx, dy, dz = P[1] - eye[1], P[2] - eye[2], P[3] - eye[3]
    local xc = dx * rx + dz * rz
    local yc = dx * ux + dy * uy + dz * uz
    local zc = dx * fx + dy * fy + dz * fz
    if zc <= 1e-3 then return nil end
    local t = math.tan(FOV / 2)
    return xc / (zc * t * aspect), yc / (zc * t)
  end

  -- Place the eye (circling the foe in DRIFT) and turn the camera until the
  -- foe's spot lands on the target point: a few Newton steps, plain math.
  local function aim(cam, t, aspect, tx, ty)
    local E, e0, eye = cam.foe, cam.eye0, cam.eye
    local a = t and ORBIT * math.sin(t * 2 * math.pi / ORBIT_PERIOD) or 0
    local c, s = math.cos(a), math.sin(a)
    local ox, oz = e0[1] - E[1], e0[3] - E[3]
    eye[1], eye[2], eye[3] = E[1] + ox * c - oz * s, e0[2], E[3] + ox * s + oz * c
    local yaw, pitch = cam.yaw, cam.pitch
    local h = 1e-4
    for _ = 1, 8 do
      local nx, ny = project(eye, yaw, pitch, aspect, E)
      if not nx then break end
      local ex, ey = tx - nx, ty - ny
      if math.abs(ex) < 1e-4 and math.abs(ey) < 1e-4 then break end
      local ax, ay = project(eye, yaw + h, pitch, aspect, E)
      local bx, by = project(eye, yaw, pitch + h, aspect, E)
      if not (ax and bx) then break end
      local j11, j12 = (ax - nx) / h, (bx - nx) / h
      local j21, j22 = (ay - ny) / h, (by - ny) / h
      local det = j11 * j22 - j12 * j21
      if math.abs(det) < 1e-9 then break end
      yaw = yaw + (ex * j22 - ey * j12) / det
      pitch = math.max(-0.3, math.min(1.3, pitch + (ey * j11 - ex * j21) / det))
    end
    cam.yaw, cam.pitch = yaw, pitch
    local cp = math.cos(pitch)
    cam.focus[1] = eye[1] + cp * math.cos(yaw) * 100
    cam.focus[2] = eye[2] - math.sin(pitch) * 100
    cam.focus[3] = eye[3] + cp * math.sin(yaw) * 100
  end

  -- the foe's slot feet as NDC of the 3D canvas (which covers the whole
  -- playfield, not just the 160x144 battle screen)
  local function foeTarget(renderer)
    local R = renderer:frameRects()
    local px = R.uox + FOE_X * R.Ux
    local py = R.uoy + FOE_Y * R.Uy
    return (px - R.vux) / R.vuw * 2 - 1, 1 - (py - R.vuy) / R.vuh * 2
  end

  -- the same ctx the overworld hands a pipeline, built for the frozen map
  local function worldCtx(game, ow)
    local renderer = game.renderer
    -- the map without its people: a trainer one step ahead would fill the
    -- shot, and the foe's pic stands where the fight is
    local view = session.view
    if not view or view.owner ~= ow then
      view = { owner = ow, state = setmetatable({ entities = {}, ghosts = {} }, { __index = ow }) }
      session.view = view
    end
    local _, _, pw, ph = renderer:playfieldRect()
    local vw, vh = renderer:worldViewSize()
    local Zoom = require("src.render.Zoom")
    local PaletteFX = require("src.render.PaletteFX")
    return {
      state = view.state, cam = ow.camera, vw = vw, vh = vh, bgY = ow.camera.y,
      width = pw, height = ph, scale = Zoom.scale(renderer:fitScale()),
      level = Pipelines.level("supervoxel69"),
      paletteFor = function(map)
        return PaletteFX.pal(game.data, ow:paletteNameFor(map or ow.map))
      end,
      spriteColors = function(map)
        if PaletteFX.usesGbcPack() then return nil end
        return PaletteFX.pal(game.data, ow:paletteNameFor(map or ow.map))
      end,
    }
  end

  local function copyInto(src)
    local g = love.graphics
    local w, h = src:getWidth(), src:getHeight()
    local dst = session.canvas
    if not dst or dst:getWidth() ~= w or dst:getHeight() ~= h then
      if dst then dst:release() end
      dst = g.newCanvas(w, h, { dpiscale = 1 })
      session.canvas = dst
    end
    g.setCanvas(dst)
    g.origin()
    g.clear(0, 0, 0, 1)
    g.setShader()
    g.setBlendMode("replace", "premultiplied")
    g.setColor(1, 1, 1, 1)
    g.draw(src, 0, 0)
    return dst
  end

  -- render the 3D shot; returns the canvas to composite, or nil
  local function render(battle)
    local V = voxelLib()
    if not V then return nil end
    local game = battle.game
    local ow = game and game.overworld
    if not (ow and ow.map and ow.player and ow.camera and game.renderer) then return nil end
    local def = Pipelines.get("supervoxel69")
    if not (def and def.drawWorld) or Pipelines.level("supervoxel69") <= 0 then return nil end
    local Voxel3D = V.require("Voxel3D")
    if not Voxel3D.available() then return nil end
    if not session.cam then session.cam = newCamera(V, ow) end
    local ctx = worldCtx(game, ow)
    local tx, ty = foeTarget(game.renderer)
    aim(session.cam, mode() == "drift" and session.t or nil, ctx.vw / ctx.vh, tx, ty)

    local out
    love.graphics.push("all")
    local ok, err = pcall(function()
      Voxel3D.camera = session.cam
      local canvas = def.drawWorld(ctx)
      Voxel3D.camera = nil
      if canvas == nil then return end
      if mode() == "drift" then out = canvas else out = copyInto(canvas) end
    end)
    Voxel3D.camera = nil
    love.graphics.pop()
    if not ok then warn("3D battle render failed: " .. tostring(err)) return nil end
    return out
  end

  local function shotFor(battle)
    if mode() == "off" or battle:wideLayout() then return nil end
    if battle.blankForAskName or battle.blackoutBlank then return nil end
    if not session or session.battle ~= battle then
      if session and session.canvas then session.canvas:release() end
      session = { battle = battle, t = 0 }
    end
    if session.failed then return nil end
    if mode() == "still" and session.still then
      session.lastShot = session.canvas
      return session.canvas
    end
    local canvas = render(battle)
    if not canvas then
      session.failed = true
      return nil
    end
    session.still = mode() == "still"
    session.lastShot = canvas
    return canvas
  end

  mod.hooks:wrap("core.update", function(next, game, dt)
    if session then
      session.t = session.t + (tonumber(dt) or 0)
      local top = game and game.stack and game.stack.states
      local alive = false
      for _, s in ipairs(top or {}) do
        if s == session.battle then alive = true break end
      end
      if not alive then
        if session.canvas then session.canvas:release() end
        session = nil
      end
    end
    return next(game, dt)
  end)

  -- ------- pics: fill the white inside a body (keyed out like the
  -- background) so the map does not show through a belly

  local filled = setmetatable({}, { __mode = "k" })

  local function readPixels(img)
    local g = love.graphics
    local w, h = img:getDimensions()
    local c = g.newCanvas(w, h, { dpiscale = 1 })
    g.push("all")
    g.setCanvas(c)
    g.origin()
    g.clear(0, 0, 0, 0)
    g.setShader()
    g.setBlendMode("replace", "premultiplied")
    g.setColor(1, 1, 1, 1)
    g.draw(img, 0, 0)
    g.pop()
    local data = c:newImageData()
    c:release()
    return data, w, h
  end

  -- Holes inside a pic (see-through pixels the background cannot reach,
  -- like a pale belly the import made transparent) are painted with the
  -- pic's palest colour, so the 3D map does not show through the body.
  -- The see-through pixels of the pic's ink box are grouped into connected
  -- areas (union-find); an area is background when it meets the box's top,
  -- left or right side, or, for a front pic, runs along the bottom row for
  -- more than LEG_GAP pixels.  A back pic stands on the text box, so its
  -- bottom row never lets background in.
  local function fillPic(img, isBack)
    local data, w, h = readPixels(img)
    local SOLID = 0.5
    local function seeThrough(x, y)
      local _, _, _, a = data:getPixel(x, y)
      return a <= SOLID
    end
    local minX, minY, maxX, maxY = w, h, -1, -1
    local paper, paperSum = { 1, 1, 1 }, -1
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local r, g, b, a = data:getPixel(x, y)
        if a > SOLID then
          minX, maxX = math.min(minX, x), math.max(maxX, x)
          minY, maxY = math.min(minY, y), math.max(maxY, y)
          if r + g + b > paperSum then paperSum, paper = r + g + b, { r, g, b } end
        end
      end
    end
    if maxX < minX then return img end
    local boxW = maxX - minX + 1
    local function cell(x, y) return (y - minY) * boxW + (x - minX) + 1 end
    local parent = {}
    local function root(i)
      while parent[i] ~= i do
        parent[i] = parent[parent[i]]
        i = parent[i]
      end
      return i
    end
    local function join(i, j)
      local ri, rj = root(i), root(j)
      if ri ~= rj then parent[rj] = ri end
    end
    for y = minY, maxY do
      for x = minX, maxX do
        if seeThrough(x, y) then
          local i = cell(x, y)
          parent[i] = i
          if x > minX and parent[i - 1] then join(i - 1, i) end
          if y > minY and parent[i - boxW] then join(i - boxW, i) end
        end
      end
    end
    local background = {}
    local function mark(x, y)
      local i = cell(x, y)
      if parent[i] then background[root(i)] = true end
    end
    for x = minX, maxX do mark(x, minY) end
    for y = minY, maxY do mark(minX, y); mark(maxX, y) end
    if not isBack then
      local longest = {}
      local runRoot, runLen = nil, 0
      for x = minX, maxX + 1 do
        local i = x <= maxX and cell(x, maxY) or nil
        local r = i and parent[i] and root(i) or nil
        if r and r == runRoot then
          runLen = runLen + 1
        else
          if runRoot then longest[runRoot] = math.max(longest[runRoot] or 0, runLen) end
          runRoot, runLen = r, r and 1 or 0
        end
      end
      for r, len in pairs(longest) do
        if len > LEG_GAP then background[r] = true end
      end
    end
    local painted = 0
    for y = minY, maxY do
      for x = minX, maxX do
        local i = cell(x, y)
        if parent[i] and not background[root(i)] then
          data:setPixel(x, y, paper[1], paper[2], paper[3], 1)
          painted = painted + 1
        end
      end
    end
    if painted == 0 then return img end
    local out = love.graphics.newImage(data)
    out:setFilter("nearest", "nearest")
    return out
  end

  local enginePicImage = BattleState.picImage
  function BattleState:picImage(img)
    local pic = enginePicImage(self, img)
    if not (self.sv69Shot and pic) then return pic end
    local hit = filled[pic]
    if hit == nil then
      local back = img == self.playerBackPic
        or (self.player and img == self.player.sprite)
      local ok, made = pcall(fillPic, pic, back)
      hit = ok and made or pic
      if not ok then warn("pic fill failed: " .. tostring(made)) end
      filled[pic] = hit
    end
    return hit
  end

  -- ------- the battle screen: drop the white field, keep everything else

  -- The battle's field is one white fill over the whole 160x144 screen
  -- (opaque for the field itself, see-through for the hit flash).  While a
  -- 3D shot is behind the battle, those fills are left out, and the two
  -- canvases the engine uses as its field (bgCanvas, and waveCanvas during
  -- a wavy screen) are emptied first so the map shows through them.
  local SCREEN_W, SCREEN_H = 160, 144
  local function isFieldFill(mode, x, y, w, h)
    if mode ~= "fill" or x ~= 0 or y ~= 0 or w ~= SCREEN_W or h ~= SCREEN_H then
      return false
    end
    local r, gg, b = love.graphics.getColor()
    return math.min(r, gg, b) >= 0.99
  end
  local function withoutField(battle, fn)
    local g = love.graphics
    for _, c in ipairs({ battle.bgCanvas or false, battle.waveCanvas or false }) do
      if c then
        g.push("all")
        g.setCanvas(c)
        g.clear(0, 0, 0, 0)
        g.pop()
      end
    end
    local realRectangle = g.rectangle
    g.rectangle = function(mode, ...)
      if isFieldFill(mode, ...) then return end
      return realRectangle(mode, ...)
    end
    local ok, err = pcall(fn, battle)
    g.rectangle = realRectangle
    if not ok then error(err, 0) end
  end

  -- ------- shadows on the ground (on the battle screen, under the pics)

  local MON_X, MON_Y, MON_SHADOW_RX = 40, 96, 26  -- back pic feet, GB px

  local function foeOnField(battle)
    local foe = battle.enemy
    return (battle.showEnemyTrainer and battle.trainerPic)
       or (foe and foe.sprite and not foe.fainted and not battle.enemyHidden
           and not battle.enemySendingOut
           and not (battle.fxHidden and battle:fxHidden(foe)))
  end

  local function monOnField(battle)
    local mon = battle.player
    return mon and mon.sprite and not mon.fainted and not battle.showPlayerBack
       and not battle.sendingOut and not (battle.safari or battle.demo)
       and (battle.introSlide or 0) == 0
       and not (battle.fxHidden and battle:fxHidden(mon))
  end

  local function halfOval(x, y, rx, ry)
    local g = love.graphics
    g.push()
    g.translate(x, y)
    g.scale(1, ry / rx)
    g.arc("fill", "pie", 0, 0, rx, math.pi, 2 * math.pi, 24)
    g.pop()
  end

  -- corners: the text box no longer covers the ground under the player's
  -- mon, so it gets a whole shadow; classic: only the half above the boxes
  local function drawShadows(battle, corners)
    if battle.fieldCleared then return end
    local g = love.graphics
    g.setColor(0, 0, 0, SHADOW.alpha)
    if foeOnField(battle) then halfOval(FOE_X, FOE_Y, SHADOW.rx, SHADOW.ry) end
    if corners and monOnField(battle) then
      g.ellipse("fill", MON_X, MON_Y, MON_SHADOW_RX, SHADOW.ry)
    end
    g.setColor(1, 1, 1, 1)
  end

  -- Paper panels behind the two HP boxes, so the names and numbers read over
  -- the map.  The two conditions are the engine's own, for when it draws
  -- each box (src/battle/BattleState.lua drawHUDs: the foe box, and the
  -- player box with hidePlayer = safari or demo).
  local PANEL_ALPHA = 0.82
  local function drawPanels(battle)
    if battle.fieldCleared then return end
    if battle.statusHUDVisible and not battle:statusHUDVisible() then return end
    local slide = battle.introSlide or 0
    local enemy = battle.enemy and not battle.showEnemyTrainer
      and not battle.enemySendingOut and not battle.enemyHudPending
      and not battle:growInScale(battle.enemy) and slide == 0
      and not battle.introBalls and not battle.enemy.fainted
    local player = battle.player and not (battle.safari or battle.demo)
      and not battle.showPlayerBack and slide == 0
    if not (enemy or player) then return end
    local g = love.graphics
    local ok, PaletteFX = pcall(require, "src.render.PaletteFX")
    local r, gr, b = 1, 1, 1
    if ok and PaletteFX.paperShade then
      local okShade, c = pcall(PaletteFX.paperShade, battle.data)
      if okShade and type(c) == "table" then r, gr, b = c[1] or 1, c[2] or 1, c[3] or 1 end
    end
    g.setColor(r, gr, b, PANEL_ALPHA)
    if enemy then g.rectangle("fill", 4, 0, 88, 30, 4, 4) end
    if player then g.rectangle("fill", 72, 56, 88, 40, 4, 4) end
    g.setColor(1, 1, 1, 1)
  end

  -- ------- HUD in the screen corners
  --
  -- The battle screen is 160x144 in the middle of the window and the 3D
  -- world fills the whole window around it.  With HUD = CORNERS the battle
  -- draws its field (world, pics, animations) as usual but NOT its HP boxes,
  -- text box and menus: those are drawn by the engine's own drawHUDs /
  -- drawTextArea into a separate 160x144 canvas, and each box is then put on
  -- the screen on its own, apart from the others:
  --   foe name/HP                         top-left corner
  --   player name/HP, text box, menus     bottom-right corner, together and
  --                                       arranged as on the Game Boy
  local corners = false        -- this frame's battle draw is in CORNERS mode
  local monsFailed = false     -- 3D mons gave up for the session
  local monsFrame, lastMons = nil, nil
  local fxCanvas, fxReady = nil, false
  local drawMons, drawFx       -- defined with the 3D mons below
  local moveColors             -- move id, move -> { main, light } (coloured anims)
  local addPerson              -- battle, "trainer"|"back", draw call -> bool
  local frModelFor             -- defined with the FireRed sprites below
  local adoptOverlays          -- defined with the prompt layer below
  local screenWorld, screenTint -- defined with the screen-wide effects below
  local addCapture, capturable -- defined with the 3D mons below
  local monAt = {}             -- side -> { x, y } screen middle of the 3D mon
  local lastModel = setmetatable({}, { __mode = "k" })  -- battler -> coloured model
  local frWhy = {}
  local watchAttacks           -- defined with the motion below
  local startEffect            -- defined with the motion below
  local frWarned = false
  local GBA_PIC = 64
  local GBA_TO_GB = 56 / 64    -- a GBA pic fills its screen about as a GB pic does
  local chrome = nil           -- the 160x144 canvas the boxes are drawn into
  local chromeReady = false
  local function noop() end
  local Timing = require("src.core.Timing")

  local chromeGray = nil       -- colour modes: the boxes before the zone pass

  local function newChromeCanvas()
    local c = love.graphics.newCanvas(160, 144, { dpiscale = 1 })
    c:setFilter("nearest", "nearest")
    return c
  end

  local function clearTo(canvas)
    local g = love.graphics
    g.setCanvas(canvas)
    g.origin()
    g.setScissor()
    g.setShader()
    g.clear(0, 0, 0, 0)
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
  end

  local function drawChrome(battle)
    local g = love.graphics
    chrome = chrome or newChromeCanvas()
    local slide = (battle.introSlide or 0) * Timing.BATTLE_SLIDE_PX_PER_FRAME
    local colour = battle:colorMode()
    g.push("all")
    local ok, err = pcall(function()
      clearTo(chrome)
      drawPanels(battle)
      g.setColor(1, 1, 1, 1)
      if colour then
        -- the same path the battle uses: gray boxes, then its own zone pass
        -- colours them (HP bar green/yellow/red, the palette's text shades)
        chromeGray = chromeGray or newChromeCanvas()
        clearTo(chromeGray)
        BattleState.drawHUDs(battle, slide)
        g.setColor(1, 1, 1, 1)
        BattleState.drawTextArea(battle)
        g.setCanvas(chrome)
        g.origin()
        g.setColor(1, 1, 1, 1)
        battle:drawZonePass(chromeGray, 0, 0)
      else
        BattleState.drawHUDs(battle, slide)
        g.setColor(1, 1, 1, 1)
        BattleState.drawTextArea(battle)
      end
    end)
    g.pop()
    if not ok then error(err, 0) end
    chromeReady = true
  end

  local engineDraw = BattleState.draw
  function BattleState:draw()
    local ok, shot = pcall(shotFor, self)
    if not ok then warn("3D battle failed: " .. tostring(shot)) shot = nil end
    local renderer = shot and self.game and self.game.renderer
    if not (renderer and renderer.setWorldOverride) then
      self.sv69Shot = nil
      self.letterboxWhite = nil
      return engineDraw(self)
    end
    self.sv69Shot = true
    pcall(adoptOverlays, self)
    local okPost, post = pcall(screenWorld, self, shot)
    if okPost and post then shot = post end
    renderer:setWorldOverride(shot)
    love.graphics.clear(0, 0, 0, 0)
    self.letterboxWhite = false
    corners = mod.options:get("hud") ~= "classic"
    pcall(drawShadows, self, corners)
    -- the field alone: the boxes (and with 3D mons, the move animations and
    -- the mons themselves) are drawn apart and composited in render.hud
    local mons = Mons and not monsFailed and mod.options:get("mons") ~= "off"
    monsFrame = mons and {} or nil
    self.sv69Mons = monsFrame
    self.drawHUDs, self.drawTextArea = noop, noop
    if mons then self.drawAnimLayer = noop end
    self.sv69Corners = corners or nil
    local okDraw, err = pcall(withoutField, self, engineDraw)
    self.drawHUDs, self.drawTextArea, self.drawAnimLayer = nil, nil, nil
    self.sv69Corners = nil
    self.sv69Mons = nil
    if not okDraw then error(err, 0) end
    if mons then
      pcall(watchAttacks, self)
      local okFx, errFx = pcall(drawFx, self)
      if not okFx then warn("3D mons: animation layer failed: " .. tostring(errFx)) end
    end
    local okChrome, errChrome = pcall(drawChrome, self)
    if not okChrome then
      warn("HUD corners failed: " .. tostring(errChrome))
      chromeReady = false
    end
  end

  -- On the Game Boy the move list's TYPE/PP box covers the player's mon, so
  -- the pics layer clips it there.  With the boxes moved away that clip would
  -- cut the mon in half, so it is dropped in CORNERS mode.
  local engineDrawPics = BattleState.drawPicsLayer
  function BattleState:drawPicsLayer(slide, sx, sy, onlySide, skipMenuClip)
    if self.sv69Corners then skipMenuClip = true end
    -- the send-out grow (out of the ball) and the retreat shrink draw the
    -- pic straight, not through drawBattlerPic: catch those draws too, so
    -- the 3D mon grows out of the ball instead of a flat pic flashing first
    local growing = {}
    if self.sv69Mons then
      for _, battler in ipairs({ self.enemy, self.player }) do
        if battler and battler.sprite
           and (self:growInScale(battler)
                or (battler.isPlayer and self.shrinkOutScale and self:shrinkOutScale(battler)))
           and capturable(self, battler) then
          local okImg, img = pcall(self.picImage, self, battler.sprite)
          if okImg and img then growing[img] = battler end
        end
      end
    end
    -- trainers and the player's back pic: FireRed pics in 3D too
    local people = {}
    if self.sv69Mons and mod.options:get("sprites") == "firered" then
      if self.showEnemyTrainer and self.trainerPic then
        local okImg, img = pcall(self.picImage, self, self.trainerPic)
        if okImg and img then people[img] = "trainer" end
      end
      if self.showPlayerBack and self.playerBackPic then
        local okImg, img = pcall(self.picImage, self, self.playerBackPic)
        if okImg and img then people[img] = "back" end
      end
    end
    if next(growing) == nil and next(people) == nil then
      return engineDrawPics(self, slide, sx, sy, onlySide, skipMenuClip)
    end
    local g = love.graphics
    local draw = g.draw
    g.draw = function(img, a, b, c, d, e, f, ...)
      local battler = growing[img]
      local person = people[img]
      if not battler and not person then return draw(img, a, b, c, d, e, f, ...) end
      local call
      if type(a) == "userdata" and a.getViewport then
        local qx, qy, qw, qh = a:getViewport()
        call = { img = img, qx = qx, qy = qy, qw = qw, qh = qh,
                 x = b, y = c, sx = e, sy = f }
      else
        local iw, ih = img:getDimensions()
        call = { img = img, qx = 0, qy = 0, qw = iw, qh = ih,
                 x = a, y = b, sx = d, sy = e }
      end
      local scx, scy, scw, sch = g.getScissor()
      if scx then call.scissor = { scx, scy, scw, sch } end
      -- step aside while the model is built (it draws the pic to read it)
      local catcher = g.draw
      g.draw = draw
      local okCap, added
      if person then
        okCap, added = pcall(addPerson, self, person, call)
      else
        okCap, added = pcall(addCapture, self, battler, call)
      end
      g.draw = catcher
      if not (okCap and added) then
        return draw(img, a, b, c, d, e, f, ...)
      end
    end
    local ok, err = pcall(engineDrawPics, self, slide, sx, sy, onlySide, skipMenuClip)
    g.draw = draw
    if not ok then error(err, 0) end
  end

  -- The zone pass colours the battle's background canvas (HP boxes, text
  -- box).  Two of its habits do not suit a 3D world behind the battle:
  --   * a palette fade (flash moves) would wash out the boxes too; it is
  --     meant for the pics, which still get it through picImage.  The pass
  --     is shown the battle's effect state without the fade.
  --   * a screen shake paints the uncovered strip in the paper colour.  The
  --     pass is drawn unshaken into a canvas of our own, and that canvas is
  --     placed shaken, so the uncovered strip shows the map instead.
  local engineDrawZone = BattleState.drawZonePass
  local zoneCanvas = nil
  local FADE_KEYS = { bgp = true, bgpSeq = true }
  function BattleState:drawZonePass(src, sx, sy)
    if not self.sv69Shot then return engineDrawZone(self, src, sx, sy) end
    local realFx = self.fx
    if realFx then
      self.fx = setmetatable({}, { __index = function(_, k)
        if FADE_KEYS[k] then return nil end
        return realFx[k]
      end })
    end
    local g = love.graphics
    local ok, err
    if (sx or 0) == 0 and (sy or 0) == 0 then
      ok, err = pcall(engineDrawZone, self, src, 0, 0)
    else
      if not zoneCanvas then
        zoneCanvas = g.newCanvas(SCREEN_W, SCREEN_H, { dpiscale = 1 })
        zoneCanvas:setFilter("nearest", "nearest")
      end
      g.push("all")
      g.setCanvas(zoneCanvas)
      g.origin()
      g.clear(0, 0, 0, 0)
      ok, err = pcall(engineDrawZone, self, src, 0, 0)
      g.pop()
      if ok then
        g.push("all")
        g.setShader()
        g.setScissor()
        g.setColor(1, 1, 1, 1)
        g.setBlendMode("alpha", "premultiplied")
        g.draw(zoneCanvas, sx, sy)
        g.pop()
      end
    end
    self.fx = realFx
    if not ok then error(err, 0) end
  end

  -- ------- 3D mons
  --
  -- drawBattlerPic is the engine's one place a battling mon's pic is drawn.
  -- When the mon is simply standing there (no substitute doll, faint slide,
  -- minimize blob, shake/slide/blink effect, fade or wavy bake), its draw is
  -- caught instead of shown: the exact image, crop, position and scale the
  -- engine chose, including the grow-out-of-the-ball scale.  The 3D model
  -- of that image is then drawn at that spot in render.hud.  Every other
  -- moment keeps the engine's flat pic.
  local monCanvas = nil
  local monSig = nil         -- what monCanvas shows (redrawn only on change)

  -- Which of the engine's pic moments the 3D model can stand in for.  The
  -- engine itself still computes every one of them (blink, shake, slides,
  -- bounce, the faint sink, grow-out-of-the-ball): its single draw call is
  -- caught with the position, crop and clip it chose.  Moments that draw
  -- something else (substitute doll, minimize blob, squish columns, the
  -- dig/slide-up rows, fades, the wavy-screen bake) keep the flat pic.
  local FLAT_KINDS = { squish = true, slideUp = true }
  function capturable(battle, battler)
    -- (battle.grayPics, the wavy screen's gray bake, is fine: the mon keeps
    -- its last coloured model below)
    if battler.substituteHP and not battler.substitutePending
       and not battler.fainted then
      return false
    end
    if battle.fxFaintActive and battle:fxFaintActive(battler)
       and battle.faintPicKind and battle:faintPicKind(battler) ~= "pic" then
      return false
    end
    local pf = battle.picFx and battle.picFx[battler]
    if pf and (pf.fade or pf.minimized or FLAT_KINDS[pf.kind]) then return false end
    return true
  end

  local engineDrawBattler = BattleState.drawBattlerPic
  function BattleState:drawBattlerPic(battler, x, y, scale, shakeX, shakeY)
    local frame = self.sv69Mons
    if not (frame and battler and capturable(self, battler)) then
      return engineDrawBattler(self, battler, x, y, scale, shakeX, shakeY)
    end
    local g = love.graphics
    local draw = g.draw
    local calls = {}
    g.draw = function(img, a, b, c, d, e, f)
      local call
      if type(a) == "userdata" and a.getViewport then
        local qx, qy, qw, qh = a:getViewport()
        call = { img = img, qx = qx, qy = qy, qw = qw, qh = qh,
                 x = b, y = c, sx = e, sy = f }
      else
        local iw, ih = img:getDimensions()
        call = { img = img, qx = 0, qy = 0, qw = iw, qh = ih,
                 x = a, y = b, sx = d, sy = e }
      end
      local sx, sy, sw, sh = g.getScissor()
      if sx then call.scissor = { sx, sy, sw, sh } end
      calls[#calls + 1] = call
    end
    local ok, err = pcall(engineDrawBattler, self, battler, x, y, scale, shakeX, shakeY)
    g.draw = draw
    if not ok then error(err, 0) end
    if #calls == 0 then return end              -- hidden this frame (blink)
    if #calls > 1 or not addCapture(self, battler, calls[1]) then
      -- more than one draw, or no model: the engine's flat pic after all
      return engineDrawBattler(self, battler, x, y, scale, shakeX, shakeY)
    end
  end

  -- one caught draw of a battler's pic -> a 3D mon in this frame's list;
  -- false when no model could be built (the caller draws the flat pic)
  function addCapture(battle, battler, it)
    local frame = battle.sv69Mons
    if not frame then return false end
    local iw, ih = it.img:getDimensions()
    -- the whole pic, even when the engine drew only its top rows (sinking)
    local fullH = (it.qw < iw) and it.qw or (ih - it.qy)
    it.fullH = fullH
    local model
    if battle.grayPics and lastModel[battler] then
      -- the wavy screen redraws the pics in gray: keep the coloured model
      model = lastModel[battler]
    else
      model = Mons.model(it.img, it.qx, it.qy, it.qw, fullH)
    end
    if not model then return false end
    if not battle.grayPics then lastModel[battler] = model end
    it.sx = tonumber(it.sx) or 1
    it.sy = tonumber(it.sy) or it.sx
    it.model = model
    it.side = battler.isPlayer and "player" or "enemy"
    local okFr, fr = pcall(frModelFor, battle, battler)
    if not okFr and not frWarned then
      frWarned = true
      warn("FireRed sprites failed: " .. tostring(fr))
    end
    if okFr and fr then
      -- the GB pic is drawn at 1x (foe) or 2x (back pic); a GBA pic at
      -- the same on-screen size is GBA_TO_GB of a GB pixel per GBA pixel
      it.fr = fr
      it.frScale = GBA_TO_GB * it.sx / (battler.isPlayer and 2 or 1)
    end
    frame[#frame + 1] = it
    return true
  end

  -- ------- FireRed sprites (MON SPRITES = FIRERED)
  --
  -- The player's own FireRed import (extracted from their ROM by the game's
  -- launcher) holds every Pokemon's GBA front and back sprite as a 64x64
  -- RGBA file named by National Dex number, the same numbers for the 151.
  -- The engine's cross-game reader (the one online trades use for a
  -- partner's game) reads them while Red is running.  Nothing is
  -- downloaded or written; when FireRed is not imported every read misses
  -- and the Game Boy pic stays.
  local frPics = {}              -- "front:16" -> Image or false
  frWhy = {}

  local function frPic(dex, side)
    local key = side .. ":" .. dex
    local hit = frPics[key]
    if hit == nil then
      hit = false
      local ok, err = pcall(function()
        local OnlineSprites = require("src.online.OnlineSprites")
        local bytes = OnlineSprites.readBytes("firered",
          "data/generated/gba/pokemon/" .. side .. "/" .. dex .. ".rgba")
        local n = GBA_PIC * GBA_PIC * 4
        if type(bytes) == "string" and #bytes >= n then
          local data = love.image.newImageData(GBA_PIC, GBA_PIC, "rgba8", bytes:sub(1, n))
          local img = love.graphics.newImage(data)
          img:setFilter("nearest", "nearest")
          hit = img
        end
      end)
      if not ok then warn("FireRed sprite " .. key .. ": " .. tostring(err)) end
      frPics[key] = hit
    end
    return hit or nil
  end

  -- ------- FireRed trainers and the player's back pic
  -- Red's trainer class -> FireRed trainer pic number (FireRed's
  -- data/generated/gba/trainers/front/<n>.rgba, 64x64).  CHIEF and
  -- Yellow's Jessie & James have none and keep the Game Boy pic.
  local TRAINER_FR = {
    OPP_YOUNGSTER = 82, OPP_BUG_CATCHER = 83, OPP_LASS = 84, OPP_SAILOR = 85,
    OPP_JR_TRAINER_M = 86, OPP_JR_TRAINER_F = 87, OPP_POKEMANIAC = 88,
    OPP_SUPER_NERD = 89, OPP_HIKER = 90, OPP_BIKER = 91, OPP_BURGLAR = 92,
    OPP_ENGINEER = 93, OPP_FISHER = 94, OPP_SWIMMER = 95, OPP_CUE_BALL = 96,
    OPP_GAMBLER = 97, OPP_BEAUTY = 98, OPP_PSYCHIC_TR = 100, OPP_ROCKER = 101,
    OPP_JUGGLER = 102, OPP_UNUSED_JUGGLER = 102, OPP_TAMER = 103,
    OPP_BIRD_KEEPER = 104, OPP_BLACKBELT = 105, OPP_RIVAL1 = 106,
    OPP_SCIENTIST = 107, OPP_GIOVANNI = 108, OPP_ROCKET = 109,
    OPP_COOLTRAINER_M = 110, OPP_COOLTRAINER_F = 111, OPP_LORELEI = 112,
    OPP_BRUNO = 113, OPP_AGATHA = 114, OPP_LANCE = 115, OPP_BROCK = 116,
    OPP_MISTY = 117, OPP_LT_SURGE = 118, OPP_ERIKA = 119, OPP_KOGA = 120,
    OPP_BLAINE = 121, OPP_SABRINA = 122, OPP_GENTLEMAN = 123,
    OPP_RIVAL2 = 124, OPP_RIVAL3 = 125, OPP_CHANNELER = 126,
    OPP_PROF_OAK = 132,
  }
  local frPeople = {}                    -- key -> model | false
  local function frPersonModel(battle, kind)
    local key
    if kind == "trainer" then
      local n = TRAINER_FR[battle.oppClass]
      -- Rocket grunts past #42 are Jessie & James in Yellow
      if not n or (battle.oppClass == "OPP_ROCKET" and battle.trainer
          and battle.trainer.picJessieJames and (battle.partyIndex or 1) >= 42) then
        return nil
      end
      key = "front/" .. n .. ".rgba"
    else
      key = "back/" .. ((battle.demo and "old_man") or "red") .. ".png"
    end
    local hit = frPeople[key]
    if hit ~= nil then return hit or nil end
    hit = false
    local ok, err = pcall(function()
      local OnlineSprites = require("src.online.OnlineSprites")
      local bytes = OnlineSprites.readBytes("firered",
        "data/generated/gba/trainers/" .. key)
      if type(bytes) ~= "string" then return end
      local data
      if key:sub(-4) == ".png" then
        data = love.image.newImageData(love.data.newByteData(bytes))
      elseif #bytes >= GBA_PIC * GBA_PIC * 4 then
        data = love.image.newImageData(GBA_PIC, GBA_PIC, "rgba8",
          bytes:sub(1, GBA_PIC * GBA_PIC * 4))
      end
      if not data then return end
      local img = love.graphics.newImage(data)
      img:setFilter("nearest", "nearest")
      -- the back pics are a column of frames: the first one stands still
      hit = Mons.model(img, 0, 0, GBA_PIC, GBA_PIC) or false
    end)
    if not ok then warn("FireRed trainer " .. key .. ": " .. tostring(err)) end
    frPeople[key] = hit
    return hit or nil
  end

  -- a trainer pic or the player's back pic drawn by the engine: stand the
  -- FireRed one in 3D where the Game Boy pic is (false: draw it flat)
  function addPerson(battle, kind, it)
    local frame = battle.sv69Mons
    if not frame then return false end
    local fr = frPersonModel(battle, kind)
    if not fr then return false end
    local iw, ih = it.img:getDimensions()
    it.fullH = (it.qw < iw) and it.qw or (ih - it.qy)
    -- the Game Boy pic's model only gives the feet to stand on
    local model = Mons.model(it.img, it.qx, it.qy, it.qw, it.fullH)
    if not model then return false end
    it.sx = tonumber(it.sx) or 1
    it.sy = tonumber(it.sy) or it.sx
    it.model = model
    it.side = kind == "trainer" and "enemy" or "player"
    it.fr = fr
    it.frScale = GBA_TO_GB * it.sx / (kind == "back" and 2 or 1)
    frame[#frame + 1] = it
    return true
  end

  -- the battler's species while it shows its own pic: not the Pokemon Tower
  -- ghost, not a Transformed copy (those keep the Game Boy pic)
  local ownPic = setmetatable({}, { __mode = "k" })   -- battler -> its first pic
  function frModelFor(battle, battler)
    if mod.options:get("sprites") ~= "firered" then
      frWhy.option = tostring(mod.options:get("sprites"))
      return nil
    end
    local ghost = battle.ghostReal and battler == battle.enemy
    if ghost then return nil end
    local first = ownPic[battler]
    if first == nil then
      ownPic[battler] = battler.sprite
      first = battler.sprite
    end
    if battler.sprite ~= first then
      frWhy[battler.isPlayer and "player" or "enemy"] = "pic changed"
      return nil
    end
    local species = battler.mon and battler.mon.species
    local def = species and battle.data and battle.data.pokemon[species]
    local dex = def and tonumber(def.dex)
    if not dex then return nil end
    local img = frPic(dex, battler.isPlayer and "back" or "front")
    if not img then return nil end
    return Mons.model(img, 0, 0, GBA_PIC, GBA_PIC)
  end

  -- ------- our own motion (MON MOTION = ON)
  --
  -- idle: a slow breath (up to 1 px up) and a slight turn back and forth;
  -- attack: a quick lunge towards the foe when its move animation starts.
  local BOB_PERIOD, BOB_PX = 1.8, 1.0
  local SWAY_PERIOD, SWAY_YAW = 4.0, 0.08
  local LUNGE_TIME, LUNGE_PX, LUNGE_YAW = 0.45, 12, 0.12
  local LUNGE_DIR = { enemy = { -1, 0.45 }, player = { 1, -0.45 } }
  local lunge = {}            -- side -> start time
  local lastAnim = nil

  -- the screen middle of a side's mon: where its 3D model stood last, else
  -- the middle of its Game Boy pic slot
  local SLOT_MID = { enemy = { 124, 32 }, player = { 40, 72 } }
  local function middleOf(battle, side)
    if monAt[side] then return monAt[side] end
    local R = battle.game.renderer:frameRects()
    local m = SLOT_MID[side]
    local dx, dy = 0, 0
    return { R.uox + m[1] * R.Ux + dx, R.uoy + m[2] * R.Uy + dy }
  end

  function startEffect(battle, name, side)
    local move = battle.data and battle.data.moves and battle.data.moves[name]
    local kind, onSelf = Fx.kindOf(move)
    if not kind then return end
    local other = side == "player" and "enemy" or "player"
    local R = battle.game.renderer:frameRects()
    local pair = moveColors and moveColors(name, move) or move.type
    Fx.start(kind, onSelf, pair, middleOf(battle, side), middleOf(battle, other),
      love.timer.getTime(), R.Ux)
  end

  function watchAttacks(battle)
    local key = battle.animPlaying and battle.animName
      and (tostring(battle.animName) .. tostring(battle.animAttackerIsPlayer)
           .. tostring(battle.animPlayer)) or nil
    if key and key ~= lastAnim then
      local name = tostring(battle.animName)
      -- moves only: system animations (ball, status, poof...) end in _ANIM
      if not name:match("_ANIM$") then
        local side = battle.animAttackerIsPlayer and "player" or "enemy"
        lunge[side] = love.timer.getTime()
        -- only the move's own animation: a charge turn plays another one
        -- (Fly's first turn is TELEPORT's), which is not this move
        local row = battle.moveAnimRow
        local own = row and row.anim == name
        if false and own and Fx then          -- the voxel cubes: retired (marghost)
          local okE, errE = pcall(startEffect, battle, name, side)
          if not okE then warn("3D effects failed: " .. tostring(errE)) end
        end
      end
    end
    lastAnim = key
  end

  local function motionFor(side, now)
    local phase = side == "player" and 0.9 or 0
    local dx, dy = 0, -BOB_PX * (0.5 + 0.5 * math.sin((now / BOB_PERIOD + phase) * 2 * math.pi))
    local yaw = SWAY_YAW * math.sin((now / SWAY_PERIOD + phase) * 2 * math.pi)
    local t0 = lunge[side]
    if t0 then
      local p = (now - t0) / LUNGE_TIME
      if p >= 1 then
        lunge[side] = nil
      elseif p >= 0 then
        local k = p < 0.3 and (p / 0.3) or (1 - (p - 0.3) / 0.7)
        k = k * k * (3 - 2 * k)
        local d = LUNGE_DIR[side]
        dx, dy = dx + d[1] * LUNGE_PX * k, dy + d[2] * LUNGE_PX * k
        yaw = yaw + (side == "player" and LUNGE_YAW or -LUNGE_YAW) * k
      end
    end
    return dx, dy, yaw
  end

  function drawMons(R)
    local items = lastMons
    lastMons = nil
    if not (items and #items > 0) then return end
    local g = love.graphics
    local w, h = g.getDimensions()
    if not monCanvas or monCanvas:getWidth() ~= w or monCanvas:getHeight() ~= h then
      if monCanvas then monCanvas:release() end
      monCanvas = g.newCanvas(w, h)
      monSig = nil
    end
    -- feet on screen: the pic's ink bottom-centre where the engine put it,
    -- plus our own motion; clipped where the engine clipped the pic (its
    -- side window during an effect, the ground line while sinking)
    local moving = mod.options:get("motion") ~= "off"
    local now = love.timer.getTime()
    local placed = {}
    local parts = { R.uox, R.uoy, R.Ux }
    for i, it in ipairs(items) do
      local m = it.model
      local dx, dy, yaw = 0, 0, 0
      if moving then dx, dy, yaw = motionFor(it.side, now) end
      local clip = nil
      local function cut(x0, y0, x1, y1)
        if clip then
          x0, y0 = math.max(x0, clip[1]), math.max(y0, clip[2])
          x1, y1 = math.min(x1, clip[1] + clip[3]), math.min(y1, clip[2] + clip[4])
        end
        clip = { x0, y0, x1 - x0, y1 - y0 }
      end
      if it.scissor then
        local sc = it.scissor
        cut(R.uox + sc[1] * R.Ux, R.uoy + sc[2] * R.Uy,
            R.uox + (sc[1] + sc[3]) * R.Ux, R.uoy + (sc[2] + sc[4]) * R.Uy)
      end
      if it.fullH and it.qh < it.fullH then
        cut(0, 0, w, R.uoy + (it.y + it.qh * it.sy) * R.Uy)
      end
      if clip then
        -- keep the window on the screen, whole pixels
        local x0 = math.max(0, math.floor(clip[1]))
        local y0 = math.max(0, math.floor(clip[2]))
        local x1 = math.min(w, math.ceil(clip[1] + clip[3]))
        local y1 = math.min(h, math.ceil(clip[2] + clip[4]))
        clip = { x0, y0, math.max(0, x1 - x0), math.max(0, y1 - y0) }
      end
      -- a FireRed model stands where the Game Boy pic's feet are
      local shown, ksx, ksy = m, it.sx, it.sy
      if it.fr then shown, ksx, ksy = it.fr, it.frScale, it.frScale end
      placed[i] = {
        model = shown, side = it.side, yaw = yaw, clip = clip,
        x = R.uox + (it.x + m.fx * it.sx + dx) * R.Ux,
        y = R.uoy + (it.y + m.fy * it.sy + dy) * R.Uy,
        sx = ksx * R.Ux, sy = ksy * R.Uy,
      }
      local pl = placed[i]
      monAt[it.side] = { pl.x, pl.y - (shown.h or 40) * pl.sy * 0.5 }
      parts[#parts + 1] = tostring(shown.mesh)
      parts[#parts + 1] = string.format("%.2f,%.2f,%.3f,%.3f,%.4f,%s", placed[i].x,
        placed[i].y, placed[i].sx, placed[i].sy, yaw,
        clip and table.concat(clip, ",") or "-")
    end
    local sig = table.concat(parts, "|")
    if sig ~= monSig then
      if not Mons.draw(monCanvas, placed) then
        monsFailed = true
        warn("3D mons failed: " .. tostring(Mons.drawError or Mons.shaderError))
        return
      end
      monSig = sig
    end
    g.push("all")
    g.origin()
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha", "premultiplied")
    g.setColor(1, 1, 1, 1)
    g.draw(monCanvas, 0, 0)
    g.pop()
  end

  -- the move animations, drawn after the mons so a hit lands on top of them
  function drawFx(battle)
    lastMons = monsFrame
    monsFrame = nil
    local g = love.graphics
    if not fxCanvas then
      fxCanvas = g.newCanvas(160, 144, { dpiscale = 1 })
      fxCanvas:setFilter("nearest", "nearest")
    end
    g.push("all")
    g.setCanvas(fxCanvas)
    g.origin()
    g.setScissor()
    g.setShader()
    g.clear(0, 0, 0, 0)
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
    local ok, err = pcall(BattleState.drawAnimLayer, battle, battle:colorMode())
    g.pop()
    if not ok then error(err, 0) end
    fxReady = true
  end

  -- ------- screen-wide effects over the whole window
  --
  -- On the Game Boy a shake, the wavy screen and the palette flashes/fades
  -- move or recolour the whole screen.  The engine does them on its 160x144
  -- battle screen; here the 3D world around it follows: the world image is
  -- shifted (shake) or bent line by line (wavy) by the same Game Boy pixel
  -- amounts, and the palette effects become a tint over the whole window.
  -- Everything costs only while the effect runs.
  local WAVY = { 0, 0, 0, 0, 0, 1, 1, 1, 2, 2, 2, 2, 2, 1, 1, 1,
                 0, 0, 0, 0, 0, -1, -1, -1, -2, -2, -2, -2, -2, -1, -1, -1 }
  local postCanvas, postQuad = nil, nil

  function screenWorld(battle, shot)
    local fx = battle.fx
    if not fx then return nil end
    local sx, sy = fx.shakeX or 0, fx.shakeY or 0
    if sx == 0 and sy == 0 and fx.shake and fx.shake > 0 then
      sx = (battle.frame or 0) % 4 < 2 and 2 or -2
    end
    local wavy = fx.wavy
    if sx == 0 and sy == 0 and not wavy then return nil end
    local renderer = battle.game and battle.game.renderer
    if not renderer then return nil end
    local R = renderer:frameRects()
    local ow, oh = shot:getDimensions()
    local g = love.graphics
    if not postCanvas or postCanvas:getWidth() ~= ow or postCanvas:getHeight() ~= oh then
      if postCanvas then postCanvas:release() end
      postCanvas = g.newCanvas(ow, oh, { dpiscale = shot:getDPIScale() })
    end
    local kx, ky = ow / R.vuw, oh / R.vuh          -- canvas px per screen px
    local mirror = require("src.render.Renderer").mirrorsWorldOverride()
    local flip = mirror and -1 or 1
    local ox = sx * R.Ux * kx
    local oy = sy * R.Uy * ky * flip
    g.push("all")
    g.setCanvas(postCanvas)
    g.origin()
    g.setScissor()
    g.setShader()
    g.clear(0, 0, 0, 0)
    g.setBlendMode("alpha", "premultiplied")
    g.setColor(1, 1, 1, 1)
    if not wavy then
      g.draw(shot, 0, 0)                 -- under the shifted copy: no gap at the edge
      g.draw(shot, ox, oy)
    else
      -- one strip per Game Boy line, offset like WavyScreen_SetSCX
      postQuad = postQuad or g.newQuad(0, 0, 1, 1, ow, oh)
      local lineH = R.Uy * ky
      local first = math.floor(-(R.uoy - R.vuy) / R.Uy) - 1
      local last = math.ceil((R.vuy + R.vuh - R.uoy) / R.Uy) + 1
      for line = first, last do
        local screenY = R.uoy + line * R.Uy - R.vuy
        local r0 = screenY * ky
        if mirror then r0 = oh - r0 - lineH end
        if r0 + lineH > 0 and r0 < oh then
          postQuad:setViewport(0, r0, ow, lineH, ow, oh)
          local off = WAVY[(line * 2 + wavy.phase) % 32 + 1] * R.Ux * kx
          g.draw(shot, postQuad, off + ox, r0 + oy)
          if off ~= 0 then                 -- fill the edge the strip left
            local quad2 = postQuad
            g.draw(shot, quad2, off > 0 and off + ox - ow or off + ox + ow, r0 + oy)
          end
        end
      end
    end
    g.pop()
    return postCanvas
  end

  -- a shade map (index = Game Boy shade 0 white .. 3 black) as a tint
  local function tintOf(map)
    if not map then return nil end
    local same = true
    for i = 0, 3 do if map[i] ~= i then same = false end end
    if same then return nil end
    if map[0] > map[3] then return 0, 0, 0, 0.72 end         -- inverted flash
    local m = (map[0] + map[1] + map[2] + map[3]) / 12      -- 0 white .. 1 black
    if m > 0.5 then return 0, 0, 0, math.min(0.92, (m - 0.5) * 2 * 0.9) end
    return 1, 1, 1, math.min(0.92, (0.5 - m) * 2 * 0.9)
  end

  function screenTint(battle)
    local fx = battle.fx
    if not fx then return end
    local r, gg, b, a = tintOf(battle:activeBgp())
    if fx.flash and fx.flash > 0 and (battle.frame or 0) % 4 < 2 then
      r, gg, b, a = 1, 1, 1, 0.85
    end
    if not a then return end
    local g = love.graphics
    g.push("all")
    g.origin()
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")
    g.setColor(r, gg, b, a)
    local w, h = g.getDimensions()
    g.rectangle("fill", 0, 0, w, h)
    g.pop()
  end

  -- boxes, GB px { x, y, w, h } on the 160x144 battle screen: the foe's
  -- name/HP box, and everything else (the player's box, the text box, the
  -- command menu, the move list and its TYPE/PP box) as one block in the
  -- Game Boy's own arrangement
  local FOE_BOX = { 0, 0, 96, 32 }
  local REST = { 0, 32, 160, 112 }
  local quads = {}
  local slices = {}

  local function placeChrome(game)
    if not (chromeReady and chrome) then return end
    chromeReady = false
    local battle = session and session.battle
    if not (battle and battle.sv69Shot) then return end
    local stack = game and game.stack
    if not stack or stack.states[stack:visibleBase()] ~= battle then return end
    local renderer = game.renderer
    if not renderer then return end
    local R = renderer:frameRects()
    local Ux, Uy = R.Ux, R.Uy
    -- how far a box moves to reach each side of the window
    local left = R.vux - R.uox
    local top = R.vuy - R.uoy
    local right = (R.vux + R.vuw) - (R.uox + 160 * Ux)
    local bottom = (R.vuy + R.vuh) - (R.uoy + 144 * Uy)
    if not corners then left, top, right, bottom = 0, 0, 0, 0 end
    local g = love.graphics
    -- 3D mons first, then the move animations over them, then the boxes
    pcall(drawMons, R)
    if Fx and Fx.active() then
      local okFx, errFx = pcall(Fx.draw, love.timer.getTime())
      if not okFx then warn("3D effects failed: " .. tostring(errFx)) Fx.clear() end
    end
    local okTint, errTint = pcall(screenTint, battle)
    if not okTint then warn("screen tint failed: " .. tostring(errTint)) end
    if fxReady and fxCanvas then
      fxReady = false
      g.push("all")
      g.origin()
      g.setShader()
      g.setScissor()
      g.setBlendMode("alpha")
      g.setColor(1, 1, 1, 1)
      local ap = battle.animPlaying and battle.animPlayer
      if ap and ap.sv69Wide and mod.options:get("effects") ~= "off" then
        -- screen-wide animation: the whole window
        local W, H = g.getDimensions()
        g.draw(fxCanvas, 0, 0, 0, W / 160, H / 144)
      else
        g.draw(fxCanvas, R.uox, R.uoy, 0, R.Ux, R.Uy)
      end
      g.pop()
    end
    g.push("all")
    g.origin()
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
    local function slice(x, y, w, h)
      local key = x .. "," .. y .. "," .. w .. "," .. h
      local b = slices[key]
      if not b then
        b = { x, y, w, h }
        slices[key] = b
      end
      return b
    end
    local function put(b, dx, dy)
      local q = quads[b]
      if not q then
        q = g.newQuad(b[1], b[2], b[3], b[4], 160, 144)
        quads[b] = q
      end
      g.draw(chrome, q, R.uox + b[1] * Ux + dx, R.uoy + b[2] * Uy + dy, 0, Ux, Uy)
    end
    -- the foe's panel starts 4 px in (drawPanels): flush it with the edge
    put(FOE_BOX, left - 4 * Ux, top)
    -- The Game Boy draws a full-width text box first and lays the menu box
    -- over its right part; with no message, the empty left part of that
    -- text box is left out so the 3D world shows there instead.
    local cutX, cutY = 0, 96
    if battle.phase == "menu" and not battle.safari then
      cutX = 64                -- BATTLE_MENU_TEMPLATE box at (8,12)
    elseif battle.phase == "moveSelect" then
      cutX, cutY = 32, 104     -- move box at (4,12), TYPE/PP box above it
    end
    -- a window over the battle (the bag) while no battle message shows:
    -- the whole text box is empty, leave it out
    local top = stack:top()
    local cur = battle.current
    local quiet = not (cur and type(cur.text) == "string" and cur.text ~= "")
    if top ~= battle and (battle.phase == "menu" or battle.phase == "messages") and quiet then
      cutX, cutY = 160, 96
    end
    if cutX > 0 then
      put(slice(0, 32, 160, cutY - 32), right, bottom)
      if cutX < 160 then
        put(slice(cutX, cutY, 160 - cutX, 144 - cutY), right, bottom)
      end
    else
      put(REST, right, bottom)
    end
    g.pop()
  end

  -- ------- windows opened over the battle
  --
  -- YES/NO prompts ("Will BROCK change POKeMON?", nicknames, learning a
  -- move...) are states of their own drawn over the battle, in Game Boy
  -- place next to the text box.  Over a 3D battle they are drawn into a
  -- layer of their own instead, put on screen last (above the 3D mons) and
  -- moved with the text box block, so they stay next to it.
  local overlay = nil
  local overlayReady = false
  local function overlayTarget()
    local g = love.graphics
    local target = g.getCanvas()
    local w, h = 160, 144
    if target then w, h = target:getDimensions() end
    if not overlay or overlay:getWidth() ~= w or overlay:getHeight() ~= h then
      overlay = g.newCanvas(w, h, { dpiscale = 1 })
      overlay:setFilter("nearest", "nearest")
    end
    if not overlayReady then
      g.push("all")
      g.setCanvas(overlay)
      g.clear(0, 0, 0, 0)
      g.pop()
      overlayReady = true
    end
    return overlay
  end

  -- called from the battle's draw: every state stacked above it draws into
  -- the overlay while this battle is a 3D one (a per-instance draw that
  -- falls back to the state's own draw otherwise)
  function adoptOverlays(battle)
    local stack = battle.game and battle.game.stack
    if not stack then return end
    local above = false
    for _, state in ipairs(stack.states) do
      if above and type(state) == "table" and not rawget(state, "sv69Draw") then
        local own = state.draw
        if type(own) == "function" then
          state.sv69Draw = own
          state.draw = function(self, ...)
            local b = session and session.battle
            if not (b == battle and b.sv69Shot and (b.game and b.game.stack)
                    and b.game.stack.states[b.game.stack:visibleBase()] == b) then
              return own(self, ...)
            end
            local g = love.graphics
            local canvas = overlayTarget()
            g.push("all")
            g.setCanvas(canvas)
            local okDraw, err = pcall(own, self, ...)
            g.pop()
            if not okDraw then error(err, 0) end
          end
        end
      end
      if state == battle then above = true end
    end
  end

  local function placeOverlay(game)
    if not (overlayReady and overlay) then return end
    overlayReady = false
    local renderer = game and game.renderer
    if not renderer then return end
    local R = renderer:frameRects()
    local dx, dy = 0, 0
    if corners then
      dx = (R.vux + R.vuw) - (R.uox + 160 * R.Ux)
      dy = (R.vuy + R.vuh) - (R.uoy + 144 * R.Uy)
    end
    local g = love.graphics
    g.push("all")
    g.origin()
    g.setShader()
    g.setScissor()
    g.setBlendMode("alpha")
    g.setColor(1, 1, 1, 1)
    g.draw(overlay, R.uox + dx, R.uoy + dy, 0, R.Ux * 160 / overlay:getWidth(),
      R.Uy * 144 / overlay:getHeight())
    g.pop()
  end

  mod.hooks:wrap("render.hud", function(next, game, vp)
    local ok, err = pcall(placeChrome, game)
    if not ok then warn("HUD corners failed: " .. tostring(err)) end
    local okO, errO = pcall(placeOverlay, game)
    if not okO then warn("prompt layer failed: " .. tostring(errO)) end
    return next(game, vp)
  end)

  -- ------- coloured Poke Ball and Transform cubes (animation tiles)
  --
  -- The game's ball toss and the closed ball that shakes are Game Boy tiles
  -- (black and white).  While a 3D battle is on, those tiles are drawn from
  -- a colour ball instead: FireRed's own battle ball (from the user's
  -- FireRed import) with MON SPRITES = FIRERED, else a red and white ball
  -- drawn here.
  -- Only these tiles change; every other animation tile is untouched.
  local AnimPlayer = require("src.battle.AnimPlayer")
  local BALL_ANIMS = { TOSS_ANIM = true, GREATTOSS_ANIM = true,
    ULTRATOSS_ANIM = true, SHAKE_ANIM = true, BLOCKBALL_ANIM = true }
  -- sheet 0 tiles: the ball (2 top, 18 bottom; the right half is X-flipped)
  -- and the tilted ball while it shakes (6 7 / 22 23)
  local UPRIGHT = { [2] = true, [18] = true }
  local TILTED = { [6] = true, [7] = true, [22] = true, [23] = true }
  local TILT = 0.38
  -- the ball being thrown (BattleState:ballChain names it)
  local thrown = "POKE_BALL"
  -- FireRed's battle ball sheet: 12 balls of 16x16 in a row (closed ones on
  -- top); Red's five are the first five columns
  local FR_COLUMN = { POKE_BALL = 0, GREAT_BALL = 1, SAFARI_BALL = 2,
    ULTRA_BALL = 3, MASTER_BALL = 4 }
  -- drawn balls when FireRed sprites are off: top colour, accent colour,
  -- and where the accent goes
  local DRAWN = {
    POKE_BALL = { { 0.92, 0.18, 0.16 }, nil, nil },
    GREAT_BALL = { { 0.22, 0.46, 0.96 }, { 0.92, 0.18, 0.16 }, "sides" },
    ULTRA_BALL = { { 0.18, 0.18, 0.22 }, { 1.00, 0.84, 0.18 }, "h" },
    MASTER_BALL = { { 0.56, 0.24, 0.78 }, { 1.00, 0.45, 0.80 }, "dots" },
    SAFARI_BALL = { { 0.44, 0.62, 0.24 }, { 0.26, 0.40, 0.14 }, "dots" },
  }
  local balls = {}                         -- cache key -> { img, sx, sy } | false

  local function drawnBall(ball)
    local spec = DRAWN[ball] or DRAWN.POKE_BALL
    local top, acc, where = spec[1], spec[2], spec[3]
    local d = love.image.newImageData(16, 16)
    for y = 0, 15 do
      for x = 0, 15 do
        local dx, dy = x - 7.5, y - 7.5
        local r = math.sqrt(dx * dx + dy * dy)
        if r <= 6.7 then
          local c
          if r > 5.7 or math.abs(dy) < 1 then
            c = { 0.12, 0.12, 0.16 }                      -- outline, band
          elseif dy < 0 then
            c = top
            if acc then
              if where == "sides" and math.abs(dx) > 2.2 and dy < -1.8 and dy > -4.5 then c = acc
              elseif where == "h" and (math.abs(math.abs(dx) - 2.2) < 0.8 or (dy < -2.2 and dy > -3.8 and math.abs(dx) < 2.6)) then c = acc
              elseif where == "dots" and ((x == 5 and y == 5) or (x == 10 and y == 5)
                  or (x == 7 and y == 3) or (x == 9 and y == 3) or (x == 4 and y == 4) or (x == 11 and y == 4)) then c = acc end
            end
            if dx < -1 and dy < -2 and dx + dy > -8 and c == top then
              c = { math.min(1, top[1] + 0.3), math.min(1, top[2] + 0.3), math.min(1, top[3] + 0.3) }
            end
          else
            c = dx > 2 and { 0.78, 0.78, 0.84 } or { 0.96, 0.96, 0.98 }  -- white bottom
          end
          if r < 2.3 then c = { 0.12, 0.12, 0.16 } end
          if r < 1.3 then c = { 1, 1, 1 } end             -- the button
          d:setPixel(x, y, c[1], c[2], c[3], 1)
        end
      end
    end
    return d
  end

  local frSheet                            -- Image | false (FireRed ball sheet)
  local function ballImage(ball)
    local useFr = mod.options:get("sprites") == "firered" and FR_COLUMN[ball]
    local key = (useFr and "fr:" or "drawn:") .. tostring(ball)
    local hit = balls[key]
    if hit ~= nil then return hit or nil end
    hit = false
    local ok, err = pcall(function()
      if useFr then
        if frSheet == nil then
          frSheet = false
          local OnlineSprites = require("src.online.OnlineSprites")
          local bytes = OnlineSprites.readBytes("firered",
            "data/generated/gba/pokemon/battle/ball_open/balls.rgba")
          local n = 192 * 48 * 4
          if type(bytes) == "string" and #bytes >= n then
            local img = love.graphics.newImage(
              love.image.newImageData(192, 48, "rgba8", bytes:sub(1, n)))
            img:setFilter("nearest", "nearest")
            frSheet = img
          end
        end
        if frSheet then hit = { frSheet, FR_COLUMN[ball] * 16, 0 } end
      end
      if not hit then
        local img = love.graphics.newImage(drawnBall(ball))
        img:setFilter("nearest", "nearest")
        hit = { img, 0, 0 }
      end
    end)
    if not ok then warn("colour ball: " .. tostring(err)) end
    balls[key] = hit
    return hit or nil
  end

  local engineBallChain = BattleState.ballChain
  BattleState.ballChain = function(self, tossAnim, caught, shakes, ball, ...)
    thrown = ball or "POKE_BALL"
    return engineBallChain(self, tossAnim, caught, shakes, ball, ...)
  end

  local engineAnimStart = AnimPlayer.start
  -- an animation that covers the Game Boy screen from edge to edge for a
  -- while (Surf's waves, Haze, Mist, Toxic) is stretched to the whole
  -- window, measured from its own frames so no move list is needed
  local WIDE_SPAN, WIDE_FRAMES = 136, 16
  local function measureWide(steps)
    local n = 0
    for _, st in ipairs(steps or {}) do
      local lo, hi = 999, -999
      for _, sp in ipairs(st.sprites or {}) do
        if sp.x > 0 and sp.x < 168 and sp.y > 0 and sp.y < 160 then
          if sp.x - 8 < lo then lo = sp.x - 8 end
          if sp.x > hi then hi = sp.x end
        end
      end
      if hi - lo >= WIDE_SPAN then
        n = n + 1
        if n >= WIDE_FRAMES then return true end
      end
    end
    return false
  end
  AnimPlayer.start = function(self, moveId, ...)
    self.sv69Anim = moveId
    engineAnimStart(self, moveId, ...)              -- returns nothing
    local ok, wide = pcall(measureWide, self.steps)
    self.sv69Wide = ok and wide or false
  end

  local quarterQuads = setmetatable({}, { __mode = "k" })   -- ball -> quads
  local function quarter(src, qx, qy)
    local per = quarterQuads[src]
    if not per then per = {}; quarterQuads[src] = per end
    local key = qx * 2 + qy
    local q = per[key]
    if not q then
      local img, sx, sy = src[1], src[2], src[3]
      local w, h = img:getDimensions()
      q = love.graphics.newQuad(sx + qx * 8, sy + qy * 8, 8, 8, w, h)
      per[key] = q
    end
    return q
  end

  -- ------- coloured move animations
  --
  -- Red on a Super Game Boy draws move animations in white and black only.
  -- During a 3D battle every move's animation tiles get a palette from the
  -- move instead: the tiles' black parts in the move's main colour, the
  -- grays in its light colour (no black).  Type colours come from fx.lua;
  -- Normal-type moves would all be gray, so they get a colour by look.
  local WIND = { 0.50, 0.84, 1.00 }
  local CLAW = { 0.96, 0.30, 0.28 }
  local SOUND = { 1.00, 0.48, 0.86 }
  local HIT = { 1.00, 0.66, 0.14 }
  local MOVE_TINT = {
    GUST = WIND, WHIRLWIND = WIND, RAZOR_WIND = WIND, SONICBOOM = WIND,
    SCRATCH = CLAW, CUT = CLAW, SLASH = CLAW, FURY_SWIPES = CLAW,
    VICEGRIP = CLAW, GUILLOTINE = CLAW, BITE = CLAW, HYPER_FANG = CLAW,
    SUPER_FANG = CLAW,
    GROWL = SOUND, ROAR = SOUND, SING = SOUND, SUPERSONIC = SOUND,
    SCREECH = SOUND,
    TRANSFORM = { 0.80, 0.52, 0.96 },
  }
  local function lighten(c, k)
    return { c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k }
  end
  -- { main, light } for a move (also the colour of its cubes)
  function moveColors(id, move)
    local main = MOVE_TINT[id]
    local light
    if main then
      light = lighten(main, 0.55)
    else
      local colors = Fx and Fx.COLORS or {}
      local pair
      if move.type == "BIRD" then pair = colors.FLYING
      elseif move.type ~= "NORMAL" then pair = colors[move.type] end
      pair = pair or { HIT, lighten(HIT, 0.55) }
      main, light = pair[1], pair[2]
    end
    return { main, light }
  end
  -- the four GB shades (white, light, dark, black) for a move
  local function movePalette(id, move)
    local c = moveColors(id, move)
    return { { 1, 1, 1 }, c[2], lighten(c[1], 0.25), c[1] }
  end
  -- SetAnimationPalette's OBJ maps, read without the SGB's white/black one
  local OBJ = { e4 = { 1, 2, 3 }, e4x = { 2, 1, 3 }, obp1 = { 3, 2, 1 } }
  local SGB_TO_GB = { f0 = "e4", f0x = "e4x" }
  local triples = {}                     -- move id -> obp key -> { c1, c2, c3 }
  local function moveColorFn(id, move)
    local per = triples[id]
    if not per then
      per = { pal = movePalette(id, move) }
      triples[id] = per
    end
    return function(sp)
      local key = SGB_TO_GB[sp.obp or "f0"] or sp.obp or "e4"
      local hit = per[key]
      if not hit then
        local m = OBJ[key] or OBJ.e4
        local P = per.pal
        hit = { P[m[1] + 1], P[m[2] + 1], P[m[3] + 1] }
        per[key] = hit
      end
      return hit
    end
  end
  local colorFns = {}                    -- move id -> colorFn

  local engineDrawSprites = AnimPlayer.drawSprites
  AnimPlayer.drawSprites = function(self, sprites, colorFn)
    if not (session and not session.failed) or type(sprites) ~= "table" then
      return engineDrawSprites(self, sprites, colorFn)
    end
    local ballTime = BALL_ANIMS[self.sv69Anim]
    if not ballTime and mod.options:get("effects") ~= "off" then
      local id = self.sv69Anim
      local battle = session.battle
      local move = id and battle and battle.data and battle.data.moves
        and battle.data.moves[id]
      if move then
        local fn = colorFns[id]
        if not fn then fn = moveColorFn(id, move); colorFns[id] = fn end
        colorFn = fn
      end
    end
    if not ballTime then
      return engineDrawSprites(self, sprites, colorFn)
    end
    local keep, mine = {}, {}
    for i = 1, #sprites do
      local sp = sprites[i]
      local swap = sp.ts == 0 and (UPRIGHT[sp.tile] or TILTED[sp.tile])
      if swap then mine[#mine + 1] = sp else keep[#keep + 1] = sp end
    end
    engineDrawSprites(self, keep, colorFn)
    if #mine == 0 then return end
    local ok, err = pcall(function()
      local g = love.graphics
      local shader = g.getShader()
      g.setShader()
      local cr, cg, cb, ca = g.getColor()
      local src = ballImage(thrown)
      for _, sp in ipairs(mine) do
        -- hardware hides sprites at the OAM extremes, as the engine does
        if sp.x > 0 and sp.x < 168 and sp.y > 0 and sp.y < 160 then
          local rx, ry = sp.x - 8, sp.y - 16
          do
            if src then
              local qx, qy, angle
              if UPRIGHT[sp.tile] then
                qx, qy, angle = sp.xf and 1 or 0, sp.tile == 18 and 1 or 0, 0
              else
                qx = (sp.tile == 7 or sp.tile == 23) and 1 or 0
                if sp.xf then qx = 1 - qx end
                qy = sp.tile >= 22 and 1 or 0
                angle = sp.xf and TILT or -TILT
              end
              -- each quarter turns about the ball's middle
              local cx, cy = rx + 8 - qx * 8, ry + 8 - qy * 8
              g.setColor(1, 1, 1, 1)
              g.draw(src[1], quarter(src, qx, qy), cx, cy, angle, 1, 1, 8 - qx * 8, 8 - qy * 8)
            end
          end
        end
      end
      g.setColor(cr, cg, cb, ca)
      g.setShader(shader)
    end)
    if not ok then warn("colour ball draw: " .. tostring(err)) end
  end

  mod.exports.version = mod.version
  mod.exports.frWhy = function() return frWhy end
  mod.exports.fxLoaded = function() return Fx ~= nil, Fx and Fx.active() end
  mod.exports.builds = function() return Mons and Mons.builds or {} end
  mod.exports.active = function() return session ~= nil and not session.failed end
  mod.exports.camera = function() return session and session.cam end
end
