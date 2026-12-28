-- SPDX-License-Identifier: GPL-3.0-or-later
-- Start-up timing log, written for gen1recomp_slot_modded.
-- On only with POKEPORT_BOOT_TIMING=1 (a commented line in
-- ports/rg35xxsp-slot/Gen1recomp.sh).  Writes boot_timing.txt in the save
-- folder (console: gen1recomp/conf/love/pokemon-love2d/boot_timing.txt),
-- emptied at every launch.  Each line: seconds since love.load, seconds
-- since the line before, then the text.
-- Besides the mark() calls (marked "marghost fork" in main.lua and the
-- Game files), every print() of the run goes in too, because the console
-- loses love's stdout: the engine's "game loaded", mod log lines such as
-- quick_state's "STATE AUTO-LOADED", SuperVoxel69 messages, and so on.
-- Gen1recomp.sh also passes its own steps in POKEPORT_BOOT_STAGES (times from
-- /proc/uptime), so the first lines show how long the script and LÖVE's own
-- start-up took before main.lua ran.

local BootTiming = {}

local FILE = "boot_timing.txt"
local MAX_LINES = 3000

local enabled = os.getenv("POKEPORT_BOOT_TIMING") == "1"
local file, start, last, lines = nil, nil, nil, 0
local seen = {}

local function now() return love.timer.getTime() end

local function write(text)
  if not file or lines >= MAX_LINES then return end
  lines = lines + 1
  local t = now()
  pcall(file.write, file, ("%8.3f %+8.3f  %s\n"):format(t - start, t - last, text))
  pcall(file.flush, file)
  last = t
end

local function open()
  -- Gen1recomp.sh empties the file once per launch; every LOVE process
  -- appends, because quitting a game restarts LOVE (HostShell.restart) to
  -- show the shelf, and that process used to wipe the first one's lines
  local info = love.filesystem.getInfo(FILE)
  local firstProcess = not info or (info.size or 0) == 0
  local ok, f = pcall(love.filesystem.newFile, FILE, "a")
  if not ok or not f then
    enabled = false
    return
  end
  file, start = f, now()
  last = start
  if not firstProcess then
    pcall(file.write, file, "\n---- LOVE restarted (back to the shelf); times below count from here\n")
  end
  -- the launch script's steps (Gen1recomp.sh boot_stage), on the same
  -- /proc/uptime clock as this moment, seconds from the script's start
  local stages = os.getenv("POKEPORT_BOOT_STAGES") or ""
  local up
  local okUp, fh = pcall(io.open, "/proc/uptime", "r")
  if okUp and fh then
    up = tonumber((fh:read("*l") or ""):match("^(%S+)"))
    fh:close()
  end
  local first, prev
  if not firstProcess then stages = "" end
  for t, name in stages:gmatch("([%d%.]+) ([^;]+);") do
    t = tonumber(t)
    first, prev = first or t, prev or t
    pcall(file.write, file, ("script %6.2f %+6.2f  %s\n"):format(t - first, t - prev, name))
    prev = t
  end
  local conf = rawget(_G, "POKEPORT_CONF_UPTIME") -- set by conf.lua
  if first and conf and firstProcess then
    pcall(file.write, file, ("script %6.2f %+6.2f  LOVE loaded, conf.lua runs\n"):format(conf - first, conf - prev))
    prev = conf
  end
  if first and up then
    pcall(file.write, file, ("script %6.2f %+6.2f  LOVE runs main.lua (times below count from here)\n")
      :format(up - first, up - prev))
  end
  -- every print of the run, timestamped
  local rawPrint = print
  print = function(...)
    rawPrint(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    write("| " .. table.concat(parts, " "))
  end
end

-- Notes a moment of the start-up.  Cheap no-op when the log is off.
function BootTiming.mark(name)
  if not enabled then return end
  if not file then open() end
  write("== " .. tostring(name))
end

-- Same, but only the first time this name is seen.
function BootTiming.once(name)
  if not enabled or seen[name] then return end
  seen[name] = true
  BootTiming.mark(name)
end

-- A short name for what the game shows on top, best effort, for frame().
local function screenName(game)
  local stack = game.stack
  local top = stack and type(stack.top) == "function" and stack:top()
  if top == nil and package.loaded["src.ui.game3.stack"] then
    local s = package.loaded["src.ui.game3.stack"]
    top = s.top and s.top()
    if top == nil and game.boot and game.boot.phase then
      return "game3 boot " .. tostring(game.boot.phase)
    end
  end
  if top == nil then return game.world and "world" or "nothing" end
  if type(top) ~= "table" then return tostring(top) end
  if top == game.overworld then return "overworld" end
  return tostring(top.screenId or top.id or top.name or top.kind or "a screen")
end

-- Called from love.draw: notes the first frame, the first game frame, and
-- each change of the top screen during the first two minutes of a game.
local frameScreen, gameSince
local nextSync = nil
function BootTiming.frame(game)
  if not enabled then return end
  BootTiming.once("first frame drawn")
  -- the console keeps written lines in memory for a while; a run ended by
  -- switching off lost them (seen 2026-12-27), so push them to the card
  -- every 10 s during the first 3 minutes
  local t = now()
  nextSync = nextSync or t + 1
  if t >= nextSync and t - start < 180 then
    nextSync = t + 10
    pcall(os.execute, "sync")
  end
  if not game then
    gameSince = nil
    return
  end
  if not gameSince then
    gameSince = now()
    frameScreen = nil
    BootTiming.mark("first game frame")
  end
  if now() - gameSince > 120 then return end
  local ok, name = pcall(screenName, game)
  name = ok and name or "?"
  if name ~= frameScreen then
    frameScreen = name
    BootTiming.mark("screen: " .. name)
  end
end

function BootTiming.enabled() return enabled end

return BootTiming
