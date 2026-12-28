-- SPDX-License-Identifier: GPL-3.0-or-later
-- Quick resume, written for gen1recomp_slot_modded.
-- With POKEPORT_QUICK_RESUME=1 (ports/rg35xxsp-slot/Gen1recomp.sh) a game
-- that has a save skips the intro movie, the title and the CONTINUE menu
-- and boots straight into the world, as if CONTINUE had been chosen
-- (quick_state then auto-loads a newer save state the way it always does).
-- Holding B while the game loads shows the normal intro and title instead,
-- for NEW GAME or OPTION.  Keyboard: hold X or Backspace.
-- Each generation's Game file asks QuickResume.wanted() at the point where
-- it would push its intro (lines marked "marghost fork").

local QuickResume = {}

local enabled = os.getenv("POKEPORT_QUICK_RESUME") == "1"

-- B (or X / Backspace) held right now.  The game reads no input while it
-- loads, so pump SDL first; pumped events stay queued for the game.
local function backHeld()
  pcall(function() love.event.pump() end)
  if love.keyboard and love.keyboard.isDown then
    local ok, down = pcall(love.keyboard.isDown, "x", "backspace")
    if ok and down then return true end
  end
  if love.joystick and love.joystick.getJoysticks then
    for _, js in ipairs(love.joystick.getJoysticks()) do
      local ok, down = pcall(function()
        return js:isGamepad() and js:isGamepadDown("b")
      end)
      if ok and down then return true end
    end
  end
  return false
end

-- Whether this boot should skip to CONTINUE.  opts = the Game's load opts.
-- The caller still checks that a save exists and falls back to the title.
function QuickResume.wanted(opts)
  if not enabled then return false end
  if opts and opts.arena then return false end
  if os.getenv("POKEPORT_DRIVER") or os.getenv("POKEPORT_AUTOPILOT") then
    return os.getenv("POKEPORT_QUICK_RESUME_TEST") == "1"
  end
  if backHeld() then
    print("quick resume: B held, showing the title")
    return false
  end
  return true
end

-- One log line (the boot timing log picks it up too).
function QuickResume.note(what)
  print("quick resume: " .. what)
end

-- When mods/quick_state has a newer state for this save (Gen 2/3), returns
-- the state's save table to continue from instead, so the world is built once
-- (from the state) and not twice (save, then the state's auto-load).
function QuickResume.preferState(game, save)
  if type(save) ~= "table" then return nil end
  local okFn, fn = pcall(function() return game.mods.exports.quick_state.resumeSave end)
  if not okFn or type(fn) ~= "function" then return nil end
  local ok, state = pcall(fn, game, save)
  if not ok then
    QuickResume.note("state check failed: " .. tostring(state))
    return nil
  end
  if type(state) ~= "table" then return nil end
  QuickResume.note("the save state is newer, starting from it")
  return state
end

return QuickResume
