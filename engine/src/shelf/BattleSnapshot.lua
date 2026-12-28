-- SPDX-License-Identifier: GPL-3.0-or-later
-- In-memory battle state for gen1recomp_slot_modded, used by
-- mods/quick_state in Gen 2 and Gen 3, where the engine has no battle
-- checkpoint (Gen 1's src/core/BattleCheckpoint.lua).
--
-- take(roots, stops) copies every table reachable from roots, except the
-- tables in stops (the game, its data, the modules...), which are shared and
-- kept as they are.  restore(snap) writes the copied values back INTO the
-- same table objects, so every live reference (the battle screen on the
-- stack, the onDone closures, the party in the save) sees the old values
-- again and the battle carries on from that moment.  A snapshot can be
-- restored again and again: the copies are never handed out.
--
-- Only call it when the battle is idle at its command menu (no coroutine,
-- animation or text in flight): functions, coroutines and userdata (images,
-- sources) are kept by reference, never copied.
--
-- reroll() gives love.math a new seed, the way a real Game Boy's timing
-- does: without it, a missed POKé BALL thrown again after a load would miss
-- again, every time.

local BattleSnapshot = {}

local getmt = debug and debug.getmetatable or getmetatable
local setmt = debug and debug.setmetatable or setmetatable

-- The stop set: the given tables, every loaded module, _G, and the first two
-- levels of game.data (moves, species... referenced straight from a battle).
function BattleSnapshot.stops(game, extra)
  local stops = {}
  local function add(t) if type(t) == "table" then stops[t] = true end end
  add(_G)
  add(package.loaded)
  for _, mod in pairs(package.loaded) do add(mod) end
  add(game)
  if type(game) == "table" then
    add(game.stack); add(game.mods); add(game.input); add(game.renderer)
    add(game.world); add(game.overworld)
    local data = game.data
    if type(data) == "table" then
      add(data)
      for _, v in pairs(data) do
        if type(v) == "table" then
          add(v)
          for _, w in pairs(v) do add(w) end
        end
      end
    end
  end
  for _, t in ipairs(extra or {}) do add(t) end
  return stops
end

function BattleSnapshot.take(roots, stops)
  local memo, metas, count = {}, {}, 0
  local function copy(v)
    if type(v) ~= "table" or stops[v] then return v end
    local c = memo[v]
    if c then return c end
    c = {}
    memo[v] = c
    count = count + 1
    metas[v] = getmt(v) or false
    for k, x in next, v do c[copy(k)] = copy(x) end
    return c
  end
  -- a root is copied even when it is in stops (a module whose fields hold
  -- the battle, in Gen 3); what it points to still stops as usual
  for _, root in ipairs(roots) do
    local was = stops[root]
    stops[root] = nil
    copy(root)
    stops[root] = was
  end
  return { memo = memo, metas = metas, count = count }
end

function BattleSnapshot.restore(snap)
  local back = {}
  for orig, c in pairs(snap.memo) do back[c] = orig end
  local function map(v)
    if type(v) == "table" then return back[v] or v end
    return v
  end
  for orig, c in pairs(snap.memo) do
    local keys = {}
    for k in next, orig do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do rawset(orig, k, nil) end
    for k, x in next, c do rawset(orig, map(k), map(x)) end
    local mt = snap.metas[orig]
    if getmt(orig) ~= (mt or nil) then pcall(setmt, orig, mt or nil) end
  end
end

function BattleSnapshot.reroll()
  if not (love and love.math and love.math.setRandomSeed) then return end
  local t = love.timer and love.timer.getTime() or os.clock()
  local low = math.floor((t * 1000003) % 2147483647)
  love.math.setRandomSeed(os.time(), low)
  math.randomseed(os.time() + low)
end

-- Gen 3 keeps its battle in module fields (Battle._st, Ui._mode, the
-- animation and sequence modules...), not in one object: the roots are every
-- loaded battle module and the session (party, bag, dex, flags).  Audio stays
-- out: its fields follow what is really playing.  (Here and not in the mod:
-- a mod's sandbox does not see the engine's package.loaded.)
local GEN3_PREFIXES = { "src.core.game3.battle.", "src.ui.game3.battle" }
local GEN3_MODULES = { ["src.ui.game3.fade"] = true, ["src.core.game3.task"] = true }

-- owner, roots, safe for the Gen 3 battle on screen; nil when there is none
function BattleSnapshot.gen3(game)
  local Battle = package.loaded["src.core.game3.battle.init"]
  if type(Battle) ~= "table" or not Battle._active or type(Battle._st) ~= "table" then
    return nil
  end
  local safe = false
  if type(Battle.menuAuxiliarySafe) == "function" then
    local ok, v = pcall(Battle.menuAuxiliarySafe, game)
    safe = ok and v == true
  end
  local roots = { Battle }
  for name, m in pairs(package.loaded) do
    if type(m) == "table" and m ~= Battle then
      local take = GEN3_MODULES[name] == true
      for _, prefix in ipairs(GEN3_PREFIXES) do
        if name:sub(1, #prefix) == prefix then take = true end
      end
      if take then roots[#roots + 1] = m end
    end
  end
  local session = (type(game) == "table" and game.session) or Battle._st.session
  if type(session) == "table" then roots[#roots + 1] = session end
  return Battle._st, roots, safe
end

-- Gen 3's own LCRNG (src/core/game3/rng.lua) gets the same shake
function BattleSnapshot.reroll3()
  local Rng = package.loaded["src.core.game3.rng"]
  if type(Rng) == "table" and type(Rng.perturb) == "function" then pcall(Rng.perturb) end
end

return BattleSnapshot
