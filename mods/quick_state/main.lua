-- SPDX-License-Identifier: GPL-3.0-or-later
-- Quick State: save states per playthrough, in 4 slots plus an AUTO slot.
--   SELECT + R2 (or F6)  save the state in the current slot
--   SELECT + L2 (or F7)  load the state of the current slot
-- The current slot is the one last saved or loaded by hand (slot 1 at
-- first); the MENU pause menu (src/shelf/PauseMenu.lua) lists the slots
-- with the place and time of each, through mod.exports.slots/save/load.
-- The AUTO slot is the one a quit saves to (PauseMenu.saveForQuit), so a
-- quit never overwrites a slot saved by hand.
-- Gen 1 uses the engine's checkpoints (overworld and safe battle points).
-- Gen 2 has no checkpoints, so it stores a copy of the save snapshot the
-- F1 quick save would write, and loads it the way F2 does. Gen 3 (FireRed
-- and the other GBA games) does the same with the engine's
-- saveGame({ snapshot = true }) and loadSnapshot (marked fork lines in
-- src/core/Game3.lua). The normal SAVE file is never written.
-- In battle: Gen 1's checkpoints save a battle at its command menu into the
-- slots like any state.  Gen 2 and Gen 3 have no such checkpoint, so there
-- SELECT+R2 / SELECT+L2 and the menu save and load ONE battle state, kept in
-- memory until the battle ends (src/shelf/BattleSnapshot.lua): save at the
-- FIGHT/PKMN/PACK/RUN menu, throw a ball, load, throw again.  After every
-- battle load the dice are re-rolled (BattleSnapshot.reroll), so the next
-- throw can go another way.  mod.exports.battleMode(game) is true while
-- that in-memory battle state is what save/load use.
-- Auto save (0.4.0): on entering a new place and after each battle, the
-- AUTO slot is saved by itself once the game is settled on the map
-- ("AUTO SAVED" shows for a second).  At most one auto save every
-- AUTO_SAVE_GAP seconds: a request inside the gap waits for its end, so
-- the newest place is still saved.  None while the auto-load is still
-- deciding, and none for the map a state load or CONTINUE brings back.
-- Auto-load: after CONTINUE, once the player stands on the map, the newest
-- state of all the slots is loaded by itself if it is newer than the normal
-- save (once per launch).
-- mod.exports.save(game, slot) / load(game, slot): slot 1..4, "auto", or
--   "battle" (the in-memory battle state, Gen 2/3); save's default is
--   "auto"; return ok, message.
-- mod.exports.slots(game): { { slot, label, createdAt, place }, ... } for
--   slots 1..4 then AUTO; createdAt is nil for an empty slot.
-- mod.exports.current(game): the current slot number.
-- mod.exports.resumeSave(game, save): Gen 2/3 only.  Given the normal save
-- that is about to be continued, returns the newest state's save table
-- instead when it is newer (the same rule as the auto-load), so a quick
-- resume (src/shelf/QuickResume.lua) builds the world once, from the state.
-- Storage: state/slot1..slot4, state/auto, and state/index (the small table
-- the menu reads: createdAt + place per slot and the current slot, so the
-- big state files are not read just to draw the list).  0.2.0's single
-- state was state/slot1, so it simply becomes slot 1.

local BattleSnapshot = require("src.shelf.BattleSnapshot")

local SLOTS = 4
local INDEX_KEY = "state/index"
local TRIGGER_ON, TRIGGER_OFF = 0.4, 0.2
local TOAST_SECONDS = 2
local AUTO_WAIT_FRAMES = 900
local AUTO_SAVE_GAP = 10
local AUTO_TOAST_SECONDS = 1

local function keyFor(slot)
  if slot == "auto" then return "state/auto" end
  return "state/slot" .. tostring(slot)
end

local function slotName(slot)
  if slot == "auto" then return "AUTO" end
  return "SLOT " .. tostring(slot)
end

local function validSlot(slot)
  if slot == "auto" or slot == "battle" then return true end
  local n = tonumber(slot)
  return n ~= nil and n == math.floor(n) and n >= 1 and n <= SLOTS
end

local function allSlots()
  local list = {}
  for i = 1, SLOTS do list[#list + 1] = i end
  list[#list + 1] = "auto"
  return list
end

return function(mod)
  local selectHeld = false
  local triggerDown = {}
  local toast, toastUntil = nil, 0
  local autoDone, autoPending, busy = false, nil, false

  local lastOk, lastText = false, nil
  -- auto save: a pending request, when the last one was written, and a
  -- quiet time after a load (its map.entered is not a new place)
  local autoSaveWanted, lastAutoSave, quietUntil = false, -math.huge, 0

  local function say(text, seconds)
    lastText = text
    toast = text
    toastUntil = love.timer.getTime() + (seconds or TOAST_SECONDS)
    mod.log:info("%s", text)
  end

  local REASONS = {
    movement_busy = "STAND STILL FIRST",
    screen_busy = "CLOSE THE MENU FIRST",
    script_busy = "WAIT A MOMENT",
    animation_busy = "WAIT A MOMENT",
    transition_busy = "WAIT A MOMENT",
    not_overworld = "NOT HERE",
    not_in_playthrough = "START A GAME FIRST",
  }

  local function why(code)
    return REASONS[code] or "NOT AT THIS POINT"
  end

  -- ------------------------------------------------------------- index ---

  -- The index, made from the state files once if it is missing (a 0.2.0
  -- state, or an index lost): only then are the state files themselves read.
  local function readIndex(game)
    local index = mod.storage:read(game, INDEX_KEY)
    if type(index) == "table" and type(index.slots) == "table" then return index end
    index = { format = 1, current = 1, slots = {} }
    for _, slot in ipairs(allSlots()) do
      local record = mod.storage:read(game, keyFor(slot))
      if type(record) == "table" and type(record.createdAt) == "number" then
        index.slots[tostring(slot)] = { createdAt = record.createdAt, place = record.place }
      end
    end
    mod.storage:write(game, INDEX_KEY, index)
    return index
  end

  local function entryOf(index, slot)
    local e = index.slots[tostring(slot)]
    if type(e) == "table" and type(e.createdAt) == "number" then return e end
    return nil
  end

  local function noteSlot(game, slot, createdAt, place)
    local index = readIndex(game)
    index.slots[tostring(slot)] = { createdAt = createdAt, place = place }
    if slot ~= "auto" then index.current = slot end
    local ok, code, msg = mod.storage:write(game, INDEX_KEY, index)
    if not ok then mod.log:warn("index write failed: %s %s", tostring(code), tostring(msg)) end
  end

  local function setCurrent(game, slot)
    if slot == "auto" then return end
    local index = readIndex(game)
    if index.current == slot then return end
    index.current = slot
    mod.storage:write(game, INDEX_KEY, index)
  end

  local function currentSlot(game)
    local ok, index = pcall(readIndex, game)
    local n = ok and type(index) == "table" and tonumber(index.current) or 1
    if not validSlot(n) or n == "auto" then n = 1 end
    return n
  end

  -- The newest slot of all, or nil: slot, entry.
  local function newestSlot(index)
    local best, bestEntry
    for _, slot in ipairs(allSlots()) do
      local e = entryOf(index, slot)
      if e and (not bestEntry or e.createdAt > bestEntry.createdAt) then
        best, bestEntry = slot, e
      end
    end
    return best, bestEntry
  end

  -- -------------------------------------------------------------- place ---

  local function placeName(game)
    local ok, name = pcall(function()
      local id, def
      if mod.generation == 3 then
        local Map = require("src.core.game3.map")
        id, def = Map.current, Map.currentDef()
      else
        local world = game.overworld or game.world
        id = world and world.map and world.map.id
      end
      if not id then return nil end
      return require("src.core.DiscordPresence").locationName(game, id, def)
    end)
    if ok and type(name) == "string" then
      -- Gen 2 names break over two lines ("NEW BARK\nTOWN")
      name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
      if name ~= "" then return name:upper() end
    end
    return nil
  end

  -- ------------------------------------------------------------ battle ---
  -- Gen 2 / Gen 3: one in-memory state for the battle on screen.

  local battleSnap -- { owner = the battle, snap = BattleSnapshot, at = time }

  -- the battle screen anywhere on the stack (the PACK opened from a battle
  -- sits on top of it)
  local function gen2Screen(game)
    local states = game.stack and game.stack.states
    if type(states) ~= "table" then return nil end
    for i = #states, 1, -1 do
      local st = states[i]
      if type(st) == "table" and type(st.battle) == "table"
          and type(st.menuAuxiliarySafe) == "function" then
        return st
      end
    end
    return nil
  end

  -- owner, roots, safe: the battle on screen (nil when none), the tables
  -- that hold it, and whether it is idle at its command menu now.
  local function battleNow(game)
    if mod.generation == 2 then
      local screen = gen2Screen(game)
      if not screen then return nil end
      local ok, safe = pcall(screen.menuAuxiliarySafe, screen)
      return screen.battle, { screen, game.save }, ok and safe == true
    end
    if mod.generation == 3 then
      return BattleSnapshot.gen3(game)
    end
    return nil
  end

  local function battleMode(game)
    if mod.generation ~= 2 and mod.generation ~= 3 then return false end
    return battleNow(game) ~= nil
  end

  local function battleSave(game)
    local owner, roots, safe = battleNow(game)
    if not safe then
      say("CAN'T SAVE: WAIT FOR THE BATTLE MENU")
      return
    end
    local t0 = love.timer.getTime()
    local snap = BattleSnapshot.take(roots, BattleSnapshot.stops(game))
    battleSnap = { owner = owner, snap = snap, at = os.time() }
    mod.log:info("battle state: %d tables in %.0f ms", snap.count,
      (love.timer.getTime() - t0) * 1000)
    lastOk = true
    say("BATTLE STATE SAVED")
  end

  local function battleLoad(game)
    local owner, _, safe = battleNow(game)
    if not battleSnap or battleSnap.owner ~= owner then
      say("NO STATE SAVED IN THIS BATTLE")
      return
    end
    if not safe then
      say("CAN'T LOAD: WAIT FOR THE BATTLE MENU")
      return
    end
    BattleSnapshot.restore(battleSnap.snap)
    BattleSnapshot.reroll()
    if mod.generation == 3 then BattleSnapshot.reroll3() end
    lastOk = true
    say("BATTLE STATE LOADED")
  end

  -- ------------------------------------------------- capture and apply ---
  -- capture(game) returns the state record, or nil and the toast's text.
  -- apply(game, record) returns true, or false and the toast's text.

  local function gen1Capture(game)
    local cap = mod.checkpoints:inspect(game)
    if not cap.canCapture then return nil, "CAN'T SAVE: " .. why(cap.reason) end
    local checkpoint, code = mod.checkpoints:capture(game)
    if not checkpoint then return nil, "CAN'T SAVE: " .. why(code) end
    return { format = 1, generation = 1, checkpoint = checkpoint }
  end

  local function gen1Apply(game, record)
    if type(record.checkpoint) ~= "table" then return false, "NO SAVED STATE" end
    local ok, code, msg = mod.checkpoints:restore(game, record.checkpoint)
    if not ok then
      mod.log:warn("restore refused: %s %s", tostring(code), tostring(msg))
      return false, "CAN'T LOAD: " .. why(code)
    end
    -- the checkpoint brings its dice back too: a missed ball would miss again
    if record.checkpoint.kind == "battle" then BattleSnapshot.reroll() end
    return true
  end

  local function gen2Allowed(game)
    return game.world and game.world.player and game:quickSaveAllowed()
  end

  local function gen2Capture(game)
    if not gen2Allowed(game) then return nil, "CAN'T SAVE: NOT AT THIS POINT" end
    return { format = 1, generation = 2, save = game:snapshotSave() }
  end

  local function gen2Apply(game, record)
    if not gen2Allowed(game) then return false, "CAN'T LOAD: NOT AT THIS POINT" end
    if type(record.save) ~= "table" then return false, "NO SAVED STATE" end
    game:continueGame(record.save)
    return true
  end

  local function gen3Capture(game)
    if not game:quickSaveAllowed() then return nil, "CAN'T SAVE: NOT AT THIS POINT" end
    local snapshot = game:saveGame({ snapshot = true })
    if type(snapshot) ~= "table" then return nil, "CAN'T SAVE: NOT AT THIS POINT" end
    return { format = 1, generation = 3, save = snapshot }
  end

  local function gen3Apply(game, record)
    if not game:quickSaveAllowed() then return false, "CAN'T LOAD: NOT AT THIS POINT" end
    if type(record.save) ~= "table" then return false, "NO SAVED STATE" end
    if not game:loadSnapshot(record.save) then return false, "CAN'T LOAD: NOT AT THIS POINT" end
    return true
  end

  local GEN = {
    [1] = { capture = gen1Capture, apply = gen1Apply },
    [2] = { capture = gen2Capture, apply = gen2Apply },
    [3] = { capture = gen3Capture, apply = gen3Apply },
  }

  local function doSave(game, slot, done)
    local gen = GEN[mod.generation]
    local place = placeName(game)
    local record, text = gen.capture(game)
    if not record then
      if done then
        mod.log:info("auto save skipped: %s", tostring(text))
      else
        say(text)
      end
      return
    end
    record.createdAt = os.time()
    record.place = place
    record.slot = slot
    local ok, wcode, msg = mod.storage:write(game, keyFor(slot), record)
    if not ok then
      mod.log:warn("storage write failed: %s %s", tostring(wcode), tostring(msg))
      say("SAVE STATE FAILED")
      return
    end
    noteSlot(game, slot, record.createdAt, place)
    lastOk = true
    if done then
      say(done, AUTO_TOAST_SECONDS)
    else
      say(slot == "auto" and "STATE SAVED (AUTO)" or ("STATE SAVED IN " .. slotName(slot)))
    end
  end

  local function doLoad(game, slot, done)
    local gen = GEN[mod.generation]
    local record = mod.storage:read(game, keyFor(slot))
    if type(record) ~= "table" then
      say(slotName(slot) .. " IS EMPTY")
      return
    end
    local ok, text = gen.apply(game, record)
    if not ok then
      say(text)
      return
    end
    setCurrent(game, slot)
    lastOk = true
    -- the map the load brings back is not a new place
    autoSaveWanted, quietUntil = false, love.timer.getTime() + 2
    say(done or (slotName(slot) .. " LOADED"))
  end

  local function act(game, what, slot, done)
    if not GEN[mod.generation] then return false, "NO STATES IN THIS GAME" end
    if not validSlot(slot) then return false, "NO SUCH SLOT" end
    busy, lastOk, lastText = true, false, nil
    local fn = what == "save" and doSave or doLoad
    if slot == "battle" then
      fn = what == "save" and battleSave or battleLoad
    end
    local ok, err = pcall(fn, game, slot, done)
    busy = false
    if not ok then
      mod.log:error("%s failed: %s", what, tostring(err))
      say(what == "save" and "SAVE STATE FAILED" or "LOAD STATE FAILED")
    end
    return lastOk, lastText
  end

  -- ------------------------------------------------------------ exports ---

  mod.exports.resumeSave = function(_, save)
    if mod.generation ~= 2 and mod.generation ~= 3 then return nil end
    if autoDone or busy or type(save) ~= "table" then return nil end
    -- storage finds the playthrough from game.save alone
    local host = { save = save }
    local slot, entry = newestSlot(readIndex(host))
    if not slot then return nil end
    local savedAt = tonumber(save.meta and save.meta.savedAt) or 0
    if entry.createdAt <= savedAt then
      mod.log:info("auto-load skipped: the normal save is newer than the states")
      return nil
    end
    local record = mod.storage:read(host, keyFor(slot))
    if type(record) ~= "table" or type(record.save) ~= "table" then return nil end
    autoDone = true
    say("STATE AUTO-LOADED")
    return record.save
  end

  mod.exports.save = function(game, slot)
    return act(game, "save", slot == nil and "auto" or slot)
  end

  mod.exports.load = function(game, slot)
    return act(game, "load", slot == nil and currentSlot(game) or slot)
  end

  mod.exports.battleMode = function(game)
    local ok, on = pcall(battleMode, game)
    return ok and on == true
  end

  mod.exports.current = function(game)
    return currentSlot(game)
  end

  mod.exports.slots = function(game)
    local ok, index = pcall(readIndex, game)
    if not ok or type(index) ~= "table" then index = { slots = {} } end
    local list = {}
    for _, slot in ipairs(allSlots()) do
      local e = entryOf(index, slot)
      list[#list + 1] = {
        slot = slot, label = slotName(slot),
        createdAt = e and e.createdAt or nil, place = e and e.place or nil,
      }
    end
    return list
  end

  -- ---------------------------------------------------------- auto-load ---

  local function settled(game)
    if mod.generation == 1 then
      return mod.checkpoints:inspect(game).canCapture == true
        and game.stack:top() == game.overworld
    end
    if mod.generation == 3 then
      return game.phase == "field" and game:quickSaveAllowed() == true
    end
    return game.world ~= nil and game.world.player ~= nil
      and game:quickSaveAllowed() == true
  end

  local function autoCheck(game)
    local pending = autoPending
    pending.frames = pending.frames + 1
    if pending.frames > AUTO_WAIT_FRAMES then
      autoPending = nil
      return
    end
    if not settled(game) then return end
    autoPending = nil
    local slot, entry = newestSlot(readIndex(game))
    if not slot then return end
    if entry.createdAt <= pending.savedAt then
      mod.log:info("auto-load skipped: the normal save is newer than the states")
      return
    end
    act(game, "load", slot, "STATE AUTO-LOADED")
  end

  mod.events:on("save.loading", function(ev)
    if autoDone or busy then return end
    autoDone = true
    local meta = ev.raw and ev.raw.meta
    autoPending = { savedAt = tonumber(meta and meta.savedAt) or 0, frames = 0 }
  end)

  -- ---------------------------------------------------------- auto save ---

  local function wantAutoSave()
    if love.timer.getTime() < quietUntil then return end
    autoSaveWanted = true
  end

  mod.events:on("map.entered", function(ev)
    local via = ev and ev.via
    if via == "boot" or via == "continue" then return end
    if ev.fromMapId ~= nil and ev.fromMapId == ev.mapId then return end
    wantAutoSave()
  end)

  mod.events:on("battle.ended", function()
    wantAutoSave()
  end)

  local function autoSaveCheck(game)
    if autoPending then return end -- the auto-load decides first
    if love.timer.getTime() - lastAutoSave < AUTO_SAVE_GAP then return end
    if battleMode(game) or not settled(game) then return end
    autoSaveWanted = false
    lastAutoSave = love.timer.getTime()
    act(game, "save", "auto", "AUTO SAVED")
  end

  mod.hooks:wrap("core.update", function(next, game, dt)
    local result = next(game, dt)
    -- the battle state goes with its battle
    if battleSnap and game and not busy then
      local ok, owner = pcall(battleNow, game)
      if ok and owner ~= battleSnap.owner then battleSnap = nil end
    end
    if autoPending and game and (game.stack or mod.generation == 3) then
      local ok, err = pcall(autoCheck, game)
      if not ok then
        autoPending = nil
        mod.log:error("auto-load failed: %s", tostring(err))
      end
    end
    if autoSaveWanted and game and not busy and (game.stack or mod.generation == 3) then
      local ok, err = pcall(autoSaveCheck, game)
      if not ok then
        autoSaveWanted = false
        mod.log:error("auto save failed: %s", tostring(err))
      end
    end
    return result
  end)

  -- -------------------------------------------------------------- input ---

  local TRIGGER_ACTION = { triggerright = "save", triggerleft = "load" }

  local function quick(game, what)
    act(game, what, battleMode(game) and "battle" or currentSlot(game))
  end

  mod.hooks:wrap("input.gamepad", function(next, game, ev)
    if ev.phase == "pressed" or ev.phase == "released" then
      if ev.button == "back" then
        selectHeld = ev.phase == "pressed"
      elseif ev.phase == "pressed" and selectHeld and TRIGGER_ACTION[ev.button] then
        quick(game, TRIGGER_ACTION[ev.button])
        return
      end
    elseif ev.phase == "axis" and TRIGGER_ACTION[ev.axis] then
      local v = tonumber(ev.value) or 0
      if not triggerDown[ev.axis] and v >= TRIGGER_ON then
        triggerDown[ev.axis] = true
        if selectHeld then
          quick(game, TRIGGER_ACTION[ev.axis])
          return
        end
      elseif triggerDown[ev.axis] and v <= TRIGGER_OFF then
        triggerDown[ev.axis] = false
      end
    end
    return next(game, ev)
  end)

  mod.hooks:wrap("input.key", function(next, game, ev)
    if ev.phase == "pressed" then
      if ev.key == "f6" then
        quick(game, "save")
        return
      elseif ev.key == "f7" then
        quick(game, "load")
        return
      end
    end
    return next(game, ev)
  end)

  mod.hooks:wrap("render.hud", function(next, game, vp)
    next(game, vp)
    if not toast then return end
    if love.timer.getTime() > toastUntil then
      toast = nil
      return
    end
    local g = love.graphics
    local scale = math.max(1, math.floor((vp.scale or 1) / 2))
    local font = g.getFont()
    local w = font:getWidth(toast) * scale + 12 * scale
    local h = font:getHeight() * scale + 8 * scale
    local x = math.floor(((vp.width or g.getWidth()) - w) / 2)
    local y = 6 * scale
    g.push("all")
    g.setColor(0, 0, 0, 0.75)
    g.rectangle("fill", x, y, w, h)
    g.setColor(1, 1, 1, 1)
    g.print(toast, x + 6 * scale, y + 4 * scale, 0, scale, scale)
    g.pop()
  end)
end
