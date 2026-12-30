-- SPDX-License-Identifier: GPL-3.0-or-later
-- Fast start for the SuperVoxel69 mod (third-party, not in this repo),
-- written for gen1recomp_slot_modded.  Without it the mod re-checks its whole
-- 3D cache at every game start (the 0-100% count behind its cover screen):
-- for Gen 1/2 it rebuilds every map's 3D source in Lua to fingerprint it,
-- for Gen 3 it re-reads every map's layout and tileset art, and it md5-checks
-- every cache file.  At gen1recomp's start, before any mod runs, this edits
-- two of the installed mod's files (only SuperVoxel69 0.1.13):
--  * lib/FullStore.lua: trusts the cache's index at start (each cache file
--    is still md5-checked when it is read for a map; a bad one makes the mod
--    build that map live, never crash);
--  * lib/FullCache.lua: Gen 1/2 trust the index too (as the mod already does
--    for Gen 3), so the per-map pass only runs when the index does not fit:
--    first build, a level/settings change, a change to the mod's files, a new
--    gen1recomp version (added to the cache identity for that); Gen 3's
--    layout catalog is kept in mod_cache/supervoxel69/full/<game>/catalog_memo;
--    it works 0.06 s per frame on its cover screen instead of 0.008; and two
--    marks go to the boot timing log (src/shelf/BootTiming.lua).
-- The edits are positions in the official files plus our own text: no line
-- of the mod is in this file.  A file is changed only when its SHA-256 is the
-- official 0.1.13 one, and kept only when the result's SHA-256 is the
-- expected one; a file already patched is skipped; anything else (another
-- version, a hand-edited file) leaves the mod untouched.
-- Each file is backed up once to <file>.before-faststart.  The mod's files
-- are part of its cache identity, so the first start after the edit builds
-- the voxel cache once more.  Delete lovegame/mod_cache/supervoxel69 to force
-- a full check or rebuild.  Called by src/mods/Loader.lua as it reads
-- options.lua (same place as src/shelf/VoxelDefaults.lua).

local VoxelFastStart = {}

local MOD_DIR = "mods/supervoxel69"

-- generated: { at = position in the original (0-based), remove = characters, insert = our text }
local FILES = {
  ["lib/FullStore.lua"] = {
    original = "04424a86f01a0a8fa3710dfc1a4661dd1460fe8bcc5a3483308a6623f4a8b2f8",
    patched = "1ce4fcb43e5f005253e969cd832e877ebe57ae215ecf0f7368a53ae2a322667c",
    edits = {
      { at = 4573, remove = 150, insert = "-- marghost patch (fast start): trust the index, each file is checked when read\n      " },
      { at = 4741, remove = 6, insert = "size" },
      { at = 4765, remove = 13, insert = "" },
    },
  },
  ["lib/FullCache.lua"] = {
    original = "c67202967d8f0cf16b780b43e1ae2446f1206a6d48975f68e32a21fecedca3c6",
    patched = "e379004b724c38520daa8c75ed433892d6dc766b1eba89574e88fcb2c75add19",
    edits = {
      { at = 18170, remove = 0, insert = " -- marghost patch (fast start): catalog memo" },
      { at = 18175, remove = 0, insert = "local md5 = V.require(\"CacheIdentity\").md5\n    local memoPath = \"full/\" .. version .. \"/catalog_memo\"\n    local stamp = md5(table.concat({ tostring(tree), version, tostring(rev),\n      tostring(require(\"src.core.Version\").engine), tostring(dependencies.catalog), table.concat(ids, \",\") }, \"|\"))\n    local memo = V.mod.cache:read(memoPath)\n    if type(memo) == \"string\" and memo:sub(1, 32) == stamp and #memo > 32 then\n      catalog = memo:sub(33)\n    else\n      " },
      { at = 18209, remove = 0, insert = "  " },
      { at = 18245, remove = 0, insert = "\n      pcall(V.mod.cache.write, V.mod.cache, memoPath, stamp .. catalog)\n    end" },
      { at = 18765, remove = 0, insert = ", require(\"src.core.Version\").engine" },
      { at = 18811, remove = 0, insert = " -- marghost patch (fast start): + engine version" },
      { at = 19116, remove = 30, insert = "" },
      { at = 19190, remove = 0, insert = " -- marghost patch (fast start): Gen 1/2 trust the index too" },
      { at = 22098, remove = 0, insert = "\n    pcall(function() require(\"src.shelf.BootTiming\").mark(\"voxel cache check start\") end) -- marghost patch (fast start)" },
      { at = 22167, remove = 0, insert = " 0.06 -- marghost patch (fast start): was" },
      { at = 22597, remove = 0, insert = "\n  if full.ready then pcall(function() require(\"src.shelf.BootTiming\").mark(\"voxel cache ready\") end) end -- marghost patch (fast start)" },
    },
  },
}

VoxelFastStart.FILES = FILES
local ORDER = { "lib/FullStore.lua", "lib/FullCache.lua" }
local done = false

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function writeFile(path, s)
  local f, err = io.open(path, "wb")
  if not f then return nil, err end
  local ok, werr = f:write(s)
  f:close()
  if not ok then return nil, werr end
  return true
end

local function sha256(s)
  return love.data.encode("string", "hex", love.data.hash("sha256", s))
end

-- The folder (on disk) that holds the installed mod, or nil.
local function modFolder()
  local fs = love and love.filesystem
  if not (fs and fs.getInfo and fs.getRealDirectory) then return nil end
  if not fs.getInfo(MOD_DIR .. "/manifest.json") then return nil end
  local base = fs.getRealDirectory(MOD_DIR .. "/manifest.json")
  return base and (base .. "/" .. MOD_DIR) or nil
end

-- The edits applied to one official file (positions counted from the end
-- first, so earlier positions stay right).
function VoxelFastStart.patch(src, edits)
  local sorted = {}
  for i, e in ipairs(edits) do sorted[i] = e end
  table.sort(sorted, function(a, b) return a.at > b.at end)
  for _, e in ipairs(sorted) do
    src = src:sub(1, e.at) .. e.insert .. src:sub(e.at + e.remove + 1)
  end
  return src
end

-- Returns the files to write ({ path, src, rel }) or nil, why.
function VoxelFastStart.plan(dir, read, hash)
  read, hash = read or readFile, hash or sha256
  local out = {}
  for _, rel in ipairs(ORDER) do
    local file = FILES[rel]
    local src = read(dir .. "/" .. rel)
    if not src then return nil, rel .. " missing" end
    local sum = hash(src)
    if sum ~= file.patched then
      if sum ~= file.original then return nil, rel .. " is not SuperVoxel69 0.1.13's" end
      local result = VoxelFastStart.patch(src, file.edits)
      if hash(result) ~= file.patched then return nil, rel .. ": unexpected result" end
      out[#out + 1] = { path = dir .. "/" .. rel, src = result, rel = rel }
    end
  end
  return out
end

function VoxelFastStart.apply()
  if done then return end
  done = true
  local dir = modFolder()
  if not dir then return end
  local plan, why = VoxelFastStart.plan(dir)
  if not plan then
    print("voxel fast start: left alone (" .. tostring(why) .. ")")
    return
  end
  for _, file in ipairs(plan) do
    local backup = file.path .. ".before-faststart"
    if not readFile(backup) then
      local original = readFile(file.path)
      local ok, err = writeFile(backup, original or "")
      if not ok then
        print("voxel fast start: no backup of " .. file.rel .. ": " .. tostring(err))
        return
      end
    end
  end
  for _, file in ipairs(plan) do
    local ok, err = writeFile(file.path, file.src)
    print("voxel fast start: " .. file.rel .. (ok and " patched" or (" failed: " .. tostring(err))))
  end
end

return VoxelFastStart
