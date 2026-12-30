-- SPDX-License-Identifier: GPL-3.0-or-later
-- The GAMES page of the slot shelf (gen1recomp_slot_modded): keeps
-- gen1recomp's games in step with the Pokemon game files on the SD card.
--
--   1. scans the card (src/shelf/GameImport.lua), with a progress line;
--   2. lists one row per game: NEW (on the card, not imported yet),
--      IMPORTED (on the card and imported: left alone, never imported
--      again) or MISSING (imported, but its file is gone from the card);
--   3. the player picks: UP / DOWN moves, A ticks or unticks a NEW or
--      MISSING game, Y ticks all NEW games (or unticks them all).  NEW games
--      start unticked (importing all of them can take 40 minutes), MISSING
--      ones ticked; IMPORTED ones are greyed out.  Each row shows the game's
--      generation and what its import costs (size, time);
--   4. START applies: ticked MISSING games are removed (their imported data
--      and their Ports cart; saves and save states stay), ticked NEW games
--      are imported one after another.  B goes back without changes.
--
-- Opened by the shelf: at start when POKEPORT_OPEN_IMPORT=1 (slot_modded's
-- "Get gen1recomp" / "gen1recomp Tools" cart sets it), and with A on the
-- empty shelf.  Drawn inside the shelf's 640x480 space with its fonts.

local GameImport = require("src.shelf.GameImport")

local GamesMenu = {}
GamesMenu.__index = GamesMenu

local W = 640
local INK = { 0.93, 0.93, 0.95 }
local DIM = { 0.62, 0.62, 0.66 }
local FAINT = { 0.38, 0.38, 0.42 }
local AMBER = { 0.98, 0.70, 0.26 }
local AMBER_BOX = { 0.30, 0.22, 0.07 }
local GREEN = { 0.42, 0.82, 0.42 }
local ORANGE = { 0.95, 0.55, 0.30 }

-- What importing a game costs: { MB on the card, seconds }, measured on
-- marghost's RG35XXSP (Blue and Crystal not measured: Red's and Gold's).
local COST = {
  red = { 7, 12 }, blue = { 7, 12 }, yellow = { 14, 16 },
  gold = { 15, 26 }, silver = { 15, 24 }, crystal = { 15, 26 },
  firered = { 117, 390 }, leafgreen = { 117, 396 },
  ruby = { 133, 372 }, sapphire = { 133, 366 }, emerald = { 176, 624 },
}
GamesMenu.COST = COST

-- A row's time: 15 S, 25 S, 6 MIN, 10 MIN.
function GamesMenu.rowTime(seconds)
  if seconds < 60 then return math.max(5, math.floor(seconds / 5 + 0.5) * 5) .. " S" end
  return math.floor(seconds / 60) .. " MIN"
end

-- The total in the summary line, rounded up past a minute: "ABOUT 7 MIN".
function GamesMenu.aboutTime(seconds)
  if seconds < 60 then return math.max(5, math.floor(seconds / 5 + 0.5) * 5) .. " S" end
  return math.ceil(seconds / 60) .. " MIN"
end

-- opts.onClose(changed) is called once when the page closes.
function GamesMenu.new(shelf, opts)
  local self = setmetatable({}, GamesMenu)
  self.shelf = shelf
  self.onClose = opts and opts.onClose
  -- opened by slot (POKEPORT_OPEN_IMPORT=1): slot rescans its Ports shelf
  -- when gen1recomp quits, so no "restart" line on the DONE screen
  self.fromSlot = opts and opts.fromSlot
  self.state = "scan"
  self.known = GameImport.loadScan()
  self.candidates = GameImport.candidates()
  self.scanIndex = 0
  self.found = {}
  self.changed = false
  return self
end

-- ------------------------------------------------------------------ steps

function GamesMenu:finishScan()
  -- forget files that are gone, so the list stays small
  local present = {}
  for _, cand in ipairs(self.candidates) do present[cand.path] = true end
  for path in pairs(self.known) do
    if not present[path] then self.known[path] = nil end
  end
  GameImport.saveScan(self.known)
  self.rows = GameImport.rows(self.found)
  self.cursor = nil
  self.actionable, self.hasNew, self.newGen3 = false, false, false
  local GameVersion = require("src.core.GameVersion")
  for i, row in ipairs(self.rows) do
    row.gen = GameVersion.generation(row.version)
    row.cost = COST[row.version] or { 0, 0 }
    row.ticked = row.status == "missing" or nil
    if row.status ~= "imported" then
      self.actionable = true
      self.cursor = self.cursor or i
    end
    if row.status == "new" then
      self.hasNew = true
      if row.gen == 3 then self.newGen3 = true end
    end
  end
  self.cursor = self.cursor or 1
  self:count()
  self.state = "list"
  print(("games page: %d file(s) checked, %d to import, %d to remove")
    :format(#self.candidates, self.toImport, self.toRemove))
end

function GamesMenu:scanStep()
  -- one file per frame: the progress line moves while big files are read
  self.scanIndex = self.scanIndex + 1
  local cand = self.candidates[self.scanIndex]
  if not cand then return self:finishScan() end
  local hash = GameImport.identify(cand, self.known)
  local version = hash and require("src.core.GameVersion").forSha1(hash)
  if version and not self.found[version] then
    self.found[version] = { path = cand.path, sha1 = hash }
  end
end

function GamesMenu:count()
  self.toImport, self.toRemove, self.mb, self.seconds = 0, 0, 0, 0
  for _, row in ipairs(self.rows) do
    if row.ticked and row.status == "new" then
      self.toImport = self.toImport + 1
      self.mb = self.mb + row.cost[1]
      self.seconds = self.seconds + row.cost[2]
    end
    if row.ticked and row.status == "missing" then self.toRemove = self.toRemove + 1 end
  end
end

function GamesMenu:moveCursor(dir)
  local n = #self.rows
  if n == 0 then return end
  self.cursor = (self.cursor - 1 + dir) % n + 1
end

function GamesMenu:tick()
  local row = self.rows[self.cursor]
  if not row or row.status == "imported" then return end
  row.ticked = not row.ticked or nil
  self:count()
end

-- Y: ticks every NEW game, or unticks them all when they all are ticked.
function GamesMenu:tickAll()
  local anyOff = false
  for _, row in ipairs(self.rows) do
    if row.status == "new" and not row.ticked then anyOff = true end
  end
  for _, row in ipairs(self.rows) do
    if row.status == "new" then row.ticked = anyOff or nil end
  end
  self:count()
end

function GamesMenu:apply()
  if self.toImport + self.toRemove == 0 then return end
  self.state = "work"
  self.queue, self.results = {}, {}
  for _, row in ipairs(self.rows) do
    if row.ticked and row.status == "missing" then self.queue[#self.queue + 1] = row end
  end
  for _, row in ipairs(self.rows) do
    if row.ticked and row.status == "new" then self.queue[#self.queue + 1] = row end
  end
  self.step = 0
  self:nextStep()
end

function GamesMenu:result(row, ok, err)
  local text = ok and (row.status == "new" and "IMPORTED" or "REMOVED") or ("FAILED: " .. tostring(err))
  self.results[#self.results + 1] = { title = row.title, ok = ok, text = text }
  print("games page: " .. row.version .. " " .. text)
  if ok then self.changed = true end
end

function GamesMenu:nextStep()
  self.job = nil
  self.step = self.step + 1
  local row = self.queue[self.step]
  if not row then
    self.state = "done"
    return
  end
  self.current = row
  if row.status == "missing" then
    local ok, err = GameImport.remove(row.version)
    self:result(row, ok, err)
    return self:nextStep()
  end
  local job, err = GameImport.start(row)
  if not job then
    self:result(row, false, err)
    return self:nextStep()
  end
  self.job = job
end

function GamesMenu:close()
  if self.closed then return end
  self.closed = true
  if self.onClose then self.onClose(self.changed) end
end

-- ------------------------------------------------------------------ input

-- name: "up" / "down" (D-pad), "play" (A), "all" (Y), "start" (START),
-- "quit" (B); anything else is ignored.
function GamesMenu:act(name)
  if self.state == "list" then
    local nothing = not self.actionable
    if name == "up" then self:moveCursor(-1)
    elseif name == "down" then self:moveCursor(1)
    elseif name == "play" then
      if nothing then self:close() else self:tick() end
    elseif name == "all" then self:tickAll()
    elseif name == "start" then self:apply()
    elseif name == "quit" then self:close() end
  elseif self.state == "scan" then
    if name == "quit" then self:close() end
  elseif self.state == "done" then
    if name == "play" or name == "start" or name == "quit" then self:close() end
  end
end

function GamesMenu:update()
  if self.state == "scan" then
    self:scanStep()
  elseif self.state == "work" and self.job then
    local status, err = GameImport.poll(self.job)
    if status == "done" then
      self:result(self.current, true)
      self:nextStep()
    elseif status == "failed" then
      self:result(self.current, false, err)
      self:nextStep()
    end
  end
end

-- ---------------------------------------------------------------- drawing

local function centred(shelf, font, text, y, colour, spacing)
  love.graphics.setColor(colour)
  shelf.spacedPrint(font, text, (W - shelf.spacedWidth(font, text, spacing)) / 2, y, spacing)
end

-- cursor = the highlighted row (list only); rows with a `ticked` field get a
-- tick box.
function GamesMenu:drawRows(rows, rightText, rightColour, cursor)
  local shelf = self.shelf
  local font = shelf.fontLegend
  local y = 84
  for i, row in ipairs(rows) do
    if i == cursor then
      love.graphics.setColor(1, 1, 1, 0.12)
      love.graphics.rectangle("fill", 40, y - 3, W - 80, 22, 4, 4)
    end
    if cursor and row.status ~= "imported" then
      love.graphics.setColor(row.ticked and INK or DIM)
      love.graphics.setLineWidth(2)
      love.graphics.rectangle("line", 50, y + 1, 13, 13, 2, 2)
      if row.ticked then love.graphics.rectangle("fill", 53, y + 4, 7, 7, 1, 1) end
    end
    love.graphics.setColor((cursor and row.status ~= "imported" and not row.ticked) and DIM or INK)
    shelf.spacedPrint(font, row.title, cursor and 74 or 56, y, 1.5)
    local text, colour = rightText(row)
    love.graphics.setColor(colour or rightColour or DIM)
    shelf.spacedPrint(font, text, W - 56 - shelf.spacedWidth(font, text, 1.5), y, 1.5)
    y = y + 23
  end
end

local function tickBox(x, y, ticked, outline, check)
  love.graphics.setLineWidth(2)
  love.graphics.setColor(outline)
  love.graphics.rectangle("line", x, y, 16, 16, 2, 2)
  if ticked then
    love.graphics.setLineWidth(3)
    love.graphics.setColor(check)
    love.graphics.line(x + 3, y + 8, x + 7, y + 12, x + 14, y + 2)
  end
end

local function rightPrint(shelf, font, text, right, y, colour)
  love.graphics.setColor(colour)
  shelf.spacedPrint(font, text, right - shelf.spacedWidth(font, text, 1.5), y, 1.5)
end

-- The pick list (marghost's approved mockup, slot._fork mockups/4-games.png).
function GamesMenu:drawList()
  local shelf = self.shelf
  local font = shelf.fontBar
  -- everything ends above the shelf's credit lines (y 390)
  local top, bottom = 70, 316
  local step = math.min(30, math.floor((bottom - top) / #self.rows))
  local fh = font:getHeight()
  for i, row in ipairs(self.rows) do
    local y = top + (i - 1) * step
    local ty = y + (step - fh) / 2
    if i == self.cursor then
      love.graphics.setColor(INK)
      love.graphics.setLineWidth(2)
      love.graphics.rectangle("line", 41, y + 1, W - 82, step - 2, 6, 6)
    end
    local imported = row.status == "imported"
    local gen3 = row.gen == 3
    tickBox(58, y + (step - 16) / 2, imported or row.ticked, imported and FAINT or INK, imported and DIM or GREEN)
    love.graphics.setColor(imported and DIM or INK)
    shelf.spacedPrint(font, row.title, 90, ty, 1.5)
    love.graphics.setColor((gen3 and not imported) and AMBER or DIM)
    shelf.spacedPrint(font, "GEN " .. row.gen, 330, ty, 1.5)
    if imported then
      rightPrint(shelf, font, "IMPORTED", W - 54, ty, DIM)
    elseif row.status == "missing" then
      rightPrint(shelf, font, row.ticked and "MISSING" or "SKIP", W - 54, ty, row.ticked and ORANGE or FAINT)
    else
      rightPrint(shelf, font, row.cost[1] .. " MB", 470, ty, DIM)
      rightPrint(shelf, font, GamesMenu.rowTime(row.cost[2]), W - 54, ty, gen3 and AMBER or DIM)
    end
  end

  if self.newGen3 then
    love.graphics.setColor(AMBER_BOX)
    love.graphics.rectangle("fill", 40, 318, W - 80, 42, 8, 8)
    centred(shelf, shelf.fontLegend, "GEN 3 GAMES TAKE 6 TO 10 MIN EACH AND USE BATTERY.", 319, AMBER, 1.5)
    centred(shelf, shelf.fontLegend, "KEEP THE CONSOLE CHARGING FOR MORE THAN ONE.", 338, AMBER, 1.5)
  end

  local summary, colour = nil, INK
  if not self.actionable then
    summary = "ALL GAMES ARE IMPORTED"
  else
    local parts = {}
    if self.toImport > 0 then
      parts[#parts + 1] = ("%d PICKED: %d MB, ABOUT %s"):format(self.toImport, self.mb, GamesMenu.aboutTime(self.seconds))
    end
    if self.toRemove > 0 then
      parts[#parts + 1] = self.toRemove .. " TO REMOVE" .. (self.toImport > 0 and "" or " (SAVES KEPT)")
    end
    if #parts == 0 then summary, colour = "NOTHING PICKED", DIM
    else summary = table.concat(parts, ", ") end
  end
  local sf = shelf.fontBar
  if shelf.spacedWidth(sf, summary, 1.5) > W - 40 then sf = shelf.fontLegend end
  centred(shelf, sf, summary, 362, colour, 1.5)
end

function GamesMenu:drawBody()
  local shelf = self.shelf
  local listing = self.state == "list" and #self.rows > 0
  centred(shelf, shelf.fontTitle, "GAMES ON THE CARD", listing and 8 or 44, INK, 3)
  if listing then
    centred(shelf, shelf.fontLegend, "PICK THE ONES YOU WILL PLAY. YOU CAN ADD MORE LATER.", 42, DIM, 1.5)
  end

  if self.state == "scan" then
    local n = #self.candidates
    centred(shelf, shelf.fontLegend, ("CHECKING FILES %d / %d"):format(math.min(self.scanIndex, n), n), 200, DIM, 2)
    return
  end

  if self.state == "list" then
    if #self.rows == 0 then
      centred(shelf, shelf.fontLegend, "NO POKEMON GAMES FOUND ON THE CARD", 180, INK, 2)
      centred(shelf, shelf.fontLegend, "COPY THEM TO GAMES/GB, GBC OR GBA", 214, DIM, 2)
      centred(shelf, shelf.fontLegend, "(THE FILE NAME MUST CONTAIN POKEMON)", 240, DIM, 2)
      return
    end
    self:drawList()
    return
  end

  if self.state == "work" then
    local row = self.current
    local title = "IMPORTING " .. (row and row.title or "")
    centred(shelf, shelf.fontLegend, title .. ("  (%d OF %d)"):format(self.step, #self.queue), 170, INK, 2)
    local job = self.job
    if job then
      centred(shelf, shelf.fontLegend, string.upper(tostring(job.stage or "")), 200, DIM, 1.5)
      local bw, bx, by = 400, (W - 400) / 2, 236
      love.graphics.setColor(FAINT)
      love.graphics.rectangle("fill", bx, by, bw, 10, 3, 3)
      love.graphics.setColor(INK)
      love.graphics.rectangle("fill", bx, by, bw * math.max(0, math.min(1, job.progress or 0)), 10, 3, 3)
    end
    centred(shelf, shelf.fontLegend, "KEEP THE CONSOLE ON", 280, DIM, 2)
    return
  end

  -- done
  self:drawRows(self.results, function(res)
    return res.text, res.ok and INK or { 0.95, 0.45, 0.40 }
  end)
  if self.changed and require("src.shelf.SlotCarts").active() and not self.fromSlot then
    centred(shelf, shelf.fontLegend, "RESTART THE CONSOLE TO SEE THE CHANGES", 340, DIM, 2)
    centred(shelf, shelf.fontLegend, "ON THE PORTS SHELF", 362, DIM, 2)
  end
end

-- The legends in the shelf's bottom bar: two lists of { button, text }
-- (button "a", "b", "y" or "start"), drawn from the left and from the right.
function GamesMenu:legends()
  if self.state == "list" then
    if not self.actionable then return { { "b", "BACK" } }, { { "a", "OK" } } end
    local left = { { "a", "PICK" } }
    if self.hasNew then left[#left + 1] = { "y", "ALL" } end
    left[#left + 1] = { "b", "BACK" }
    local right = {}
    if self.toImport > 0 then right[1] = { "start", "START IMPORT" }
    elseif self.toRemove > 0 then right[1] = { "start", "REMOVE" } end
    return left, right
  elseif self.state == "scan" then
    return { { "b", "BACK" } }, {}
  elseif self.state == "done" then
    return {}, { { "a", "DONE" } }
  end
  return {}, {}
end

return GamesMenu
