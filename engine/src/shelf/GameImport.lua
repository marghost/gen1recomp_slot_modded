-- SPDX-License-Identifier: GPL-3.0-or-later
-- The GAMES page's work, without any drawing (gen1recomp_slot_modded):
-- find the Pokemon game files on the SD card, tell which are new, imported or
-- gone, import the new ones and remove the gone ones.
--
-- Where it looks: slot's game folders $SLOT_ROOT/Games/GB, GBC and GBA (and
-- one level of subfolders), plus the game folder itself (lovegame/, where the
-- README tells players to copy their files).  Only .gb/.gbc/.gba/.zip files
-- whose NAME contains "pok" are read (Pokemon, Pokémon, POKE...), so a big
-- game collection is not read file by file.  Each file's SHA-1 is remembered
-- by path + size in shelf_games_scan.txt, so only new files are read again.
--
-- Importing and removing follow the importer's own steps (the GPL ROM
-- import, verification and cache logic of src/import, not the launcher):
--   import = SHA-1 -> game (GameVersion.forSha1), clear that game's cache,
--            fill it in src/import/ExtractThread.lua, publish the completion
--            marker (CacheContract.publish), remember the file (RomSources);
--   remove = clear that game's cache (data/generated, assets/generated and
--            the marker under its prefix, e.g. red/) and forget the file.
-- Saves (saves/), save states (mod_storage/), options and box art are never
-- touched: putting the file back and importing again brings the game back
-- with its progress.

local GameVersion = require("src.core.GameVersion")

local GameImport = {}

GameImport.SCAN_FILE = "shelf_games_scan.txt"
local EXTENSIONS = { gb = true, gbc = true, gba = true, zip = true }
local ROM_SIZES = { [1024 * 1024] = true, [2 * 1024 * 1024] = true, [16 * 1024 * 1024] = true }
local MAX_ZIP = 64 * 1024 * 1024

local function SaveData() return require("src.core.SaveData") end

local function sha1(data)
  local digest = love.data.hash("sha1", data)
  if type(digest) == "userdata" and digest.getString then digest = digest:getString() end
  return love.data.encode("string", "hex", digest)
end

-- Games the player can import here (Emerald stays hidden until the official
-- build shows it, like in the original layout).
local function shown(version)
  local ok, SecretGames = pcall(require, "src.import.SecretGames")
  if not ok then return true end
  local okV, visible = pcall(SecretGames.visible, version)
  return not okV or visible
end

-- ------------------------------------------------------------ where to look

-- slot's card root, or nil when not under slot.
function GameImport.slotRoot()
  local root = os.getenv("SLOT_ROOT")
  if root and root ~= "" then return root end
  if require("src.shelf.SlotCarts").active() then return "/mnt/sdcard" end
  return nil
end

function GameImport.folders()
  local dirs = {}
  local root = GameImport.slotRoot()
  if root then
    for _, sub in ipairs({ "GB", "GBC", "GBA" }) do
      dirs[#dirs + 1] = root .. "/Games/" .. sub
    end
  end
  local game = SaveData().portableBaseDir()
  if game then dirs[#dirs + 1] = game end
  return dirs
end

function GameImport.wanted(name)
  if name:sub(1, 1) == "." then return false end
  local ext = name:match("%.([%w]+)$")
  if not ext or not EXTENSIONS[ext:lower()] then return false end
  return name:lower():find("pok", 1, true) ~= nil
end

-- Every wanted file in the folders and their direct subfolders, sorted.
function GameImport.candidates(dirs)
  local SD = SaveData()
  local out, seen = {}, {}
  local function add(path)
    if seen[path] then return end
    local st = SD.statNative(path)
    if st and st.type == "file" and st.size then
      seen[path] = true
      out[#out + 1] = { path = path, size = st.size, name = path:match("([^/]+)$") }
    end
  end
  for _, dir in ipairs(dirs or GameImport.folders()) do
    for _, name in ipairs(SD.listNative(dir) or {}) do
      local path = dir .. "/" .. name
      if GameImport.wanted(name) then
        add(path)
      elseif name:sub(1, 1) ~= "." and SD.isDirNative(path) then
        for _, inner in ipairs(SD.listNative(path) or {}) do
          if GameImport.wanted(inner) then add(path .. "/" .. inner) end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.path < b.path end)
  return out
end

-- ------------------------------------------------------- remembered SHA-1s

local function scanFs() return SaveData().persistenceFs(love.filesystem) end

function GameImport.loadScan()
  local known = {}
  local ok, text = pcall(function() return scanFs().read(GameImport.SCAN_FILE) end)
  if not ok or type(text) ~= "string" then return known end
  for line in text:gmatch("[^\n]+") do
    local size, hash, path = line:match("^(%d+)\t(%x*)\t(.+)$")
    if size then known[path] = { size = tonumber(size), sha1 = hash ~= "" and hash or nil } end
  end
  return known
end

function GameImport.saveScan(known)
  local lines = {}
  for path, rec in pairs(known) do
    lines[#lines + 1] = rec.size .. "\t" .. (rec.sha1 or "") .. "\t" .. path
  end
  table.sort(lines)
  pcall(function() scanFs().write(GameImport.SCAN_FILE, table.concat(lines, "\n") .. "\n") end)
end

-- The ROM bytes inside a file (a .zip is opened), or nil + why not.
function GameImport.romBytes(path)
  local f = SaveData().openNative(path, "rb")
  if not f then return nil, "can't read the file" end
  local data = f:read("*a")
  f:close()
  if type(data) ~= "string" then return nil, "can't read the file" end
  local RomArchive = require("src.import.RomArchive")
  if RomArchive.kind(data) then
    if #data > MAX_ZIP then return nil, "zip too big" end
    local bytes = RomArchive.unwrap(data, path:match("([^/]+)$"), {
      isRomName = function(n) local e = n:match("%.(%w+)$"); return e ~= nil and EXTENSIONS[e:lower()] and e:lower() ~= "zip" end,
      acceptedSize = function(n) return ROM_SIZES[n] == true end,
      prefer = function(candidate) return GameVersion.forSha1(sha1(candidate)) ~= nil end,
    })
    if not bytes then return nil, "no game in the zip" end
    data = bytes
  end
  if not ROM_SIZES[#data] then return nil, "not a supported size" end
  return data
end

-- SHA-1 of a candidate, from the remembered list when path + size match.
-- Returns sha1 (or nil when the file is no game), and whether it was read.
function GameImport.identify(cand, known)
  local rec = known[cand.path]
  if rec and rec.size == cand.size then return rec.sha1, false end
  local hash
  if cand.size <= MAX_ZIP then
    local data = GameImport.romBytes(cand.path)
    if data then hash = sha1(data) end
  end
  known[cand.path] = { size = cand.size, sha1 = hash }
  return hash, true
end

-- ------------------------------------------------------------------ status

function GameImport.isReady(version)
  local ok, ready = pcall(require("src.import.RomImporter").isReady, version)
  return ok and ready == true
end

-- found = { [version] = { path=, sha1= } } from the scan.  Returns one row
-- per game that is on the card or imported, in the shelf's order:
-- { version, title, status = "new" | "imported" | "missing", path, sha1 }.
function GameImport.rows(found, isReady)
  isReady = isReady or GameImport.isReady
  local rows = {}
  for _, version in ipairs(GameVersion.ORDER) do
    local file = found[version]
    local ready = isReady(version)
    local status
    if file and ready then status = "imported"
    elseif file then status = "new"
    elseif ready then status = "missing" end
    if status and (shown(version) or ready) then
      local info = GameVersion.info(version) or {}
      rows[#rows + 1] = {
        version = version,
        title = string.upper(info.displayName or version),
        status = status,
        path = file and file.path or nil,
        sha1 = file and file.sha1 or nil,
      }
    end
  end
  return rows
end

-- ------------------------------------------------------------------ remove

-- What the importer clears before it fills a game's cache again.
local function clearCache(version)
  local CacheFs = require("src.import.CacheFs")
  local CacheContract = require("src.import.CacheContract")
  local prefix = GameVersion.cachePrefix(version)
  local function removeTree(path)
    local info = love.filesystem.getInfo(path)
    if not info then return end
    if info.type == "directory" then
      for _, child in ipairs(love.filesystem.getDirectoryItems(path)) do
        removeTree(path .. "/" .. child)
      end
    end
    love.filesystem.remove(path)
  end
  local saved = CacheFs.prefix
  CacheFs.prefix = prefix
  local ok, err = pcall(function()
    -- the save-directory copy (a non-portable host) ...
    removeTree(prefix .. "data/generated")
    removeTree(prefix .. "assets/generated")
    love.filesystem.remove(prefix .. CacheContract.MARKER_PATH)
    -- ... and the game-folder copy (portable, as on the console)
    CacheFs.removeTree("data/generated")
    CacheFs.removeTree("assets/generated")
    CacheFs.remove(CacheContract.MARKER_PATH)
  end)
  CacheFs.prefix = saved
  return ok, err
end

-- Removes the game's imported data; its saves stay.  Returns ok, error.
function GameImport.remove(version)
  local ok, err = clearCache(version)
  if not ok then return false, tostring(err) end
  pcall(require("src.import.RomSources").drop, version)
  if GameImport.isReady(version) then return false, "still imported (built-in data)" end
  return true
end

-- ------------------------------------------------------------------ import

local jobCount = 0

-- Starts importing one game file.  Returns a job (poll it with
-- GameImport.poll each frame) or nil + why not.
function GameImport.start(row)
  local data, why = GameImport.romBytes(row.path)
  if not data then return nil, why end
  local hash = sha1(data)
  local version = GameVersion.forSha1(hash)
  if version ~= row.version then return nil, "the file changed, scan again" end
  if not (love.thread and love.thread.newThread) then return nil, "no threads" end
  local cleared, clearError = clearCache(version)
  if not cleared then return nil, tostring(clearError) end
  jobCount = jobCount + 1
  local progressName = "games_import_progress_" .. jobCount
  local resultName = "games_import_result_" .. jobCount
  local okT, thread = pcall(love.thread.newThread, "src/import/ExtractThread.lua")
  if not okT or not thread then return nil, "can't start the import" end
  thread:start(version, GameVersion.cachePrefix(version), data, progressName, resultName, hash)
  return {
    version = version,
    path = row.path,
    sha1 = hash,
    thread = thread,
    progressCh = love.thread.getChannel(progressName),
    resultCh = love.thread.getChannel(resultName),
    progress = 0,
    stage = "Starting",
  }
end

-- What the importer does once the thread has filled the cache.
local function complete(job)
  local CacheFs = require("src.import.CacheFs")
  local CacheContract = require("src.import.CacheContract")
  local saved = CacheFs.prefix
  CacheFs.prefix = GameVersion.cachePrefix(job.version)
  local ok, err = CacheContract.publish(job.version, CacheFs, job.sha1)
  CacheFs.prefix = saved
  if not ok then error("could not finish the game data: " .. tostring(err)) end
  local SaveConvert = package.loaded["src.save_convert.SaveConvert"]
  if GameVersion.generation(job.version) == 2 and SaveConvert then
    SaveConvert.invalidateGen2Data(job.version)
  end
  local RomSources = require("src.import.RomSources")
  pcall(RomSources.remember, job.version,
    { sha1 = job.sha1, at = os.time(), path = RomSources.absolute(job.path) })
end

-- Returns "working" (job.progress 0..1 and job.stage updated), "done", or
-- "failed" + the error.
function GameImport.poll(job)
  local msg = job.progressCh:pop()
  while msg do
    if type(msg) == "table" then
      job.stage = msg.stage or job.stage
      if msg.total and msg.total > 0 then job.progress = msg.progress / msg.total end
    end
    msg = job.progressCh:pop()
  end
  local res = job.resultCh:pop()
  if not res then
    local threadError = job.thread:getError()
    if threadError then return "failed", tostring(threadError) end
    return "working"
  end
  if type(res) ~= "table" or not res.ok then
    return "failed", tostring(type(res) == "table" and res.error or res)
  end
  local ok, err = pcall(complete, job)
  if not ok then return "failed", tostring(err) end
  job.progress = 1
  return "done"
end

return GameImport
