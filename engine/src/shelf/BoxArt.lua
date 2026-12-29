-- SPDX-License-Identifier: GPL-3.0-or-later
-- Real box art for the slot shelf's cart labels (gen1recomp_slot_modded).
--
-- Images come from libretro-thumbnails, the artwork set RetroArch and most
-- frontends use.  Each game's box is downloaded once, in a background thread
-- (src/shelf/boxart_worker.lua, through HostShell's curl transport), the
-- first time the shelf sees that game imported without art, and kept in
-- shelf_art/<version>.png next to the save data (the game folder in portable
-- mode).  No art is shipped in the repo.  A failed download just leaves the
-- title-logo label and is tried again on the next start.

local BoxArt = {}

local BASE = "https://raw.githubusercontent.com/libretro-thumbnails/"
local GB, GBC, GBA = "Nintendo_-_Game_Boy", "Nintendo_-_Game_Boy_Color",
  "Nintendo_-_Game_Boy_Advance"

-- USA boxes.  Crystal's "(Rev 1)" name is a git symlink upstream, so the
-- file it points at is named instead.
local NAMES = {
  red = { GB, "Pokemon - Red Version (USA, Europe) (SGB Enhanced).png" },
  blue = { GB, "Pokemon - Blue Version (USA, Europe) (SGB Enhanced).png" },
  yellow = { GB, "Pokemon - Yellow Version - Special Pikachu Edition (USA, Europe) (CGB+SGB Enhanced).png" },
  gold = { GBC, "Pokemon - Gold Version (USA, Europe) (SGB Enhanced) (GB Compatible).png" },
  silver = { GBC, "Pokemon - Silver Version (USA, Europe) (SGB Enhanced) (GB Compatible).png" },
  crystal = { GBC, "Pokemon - Crystal Version (USA).png" },
  firered = { GBA, "Pokemon - FireRed Version (USA, Europe).png" },
  leafgreen = { GBA, "Pokemon - LeafGreen Version (USA, Europe).png" },
  ruby = { GBA, "Pokemon - Ruby Version (USA, Europe).png" },
  sapphire = { GBA, "Pokemon - Sapphire Version (USA, Europe).png" },
  emerald = { GBA, "Pokemon - Emerald Version (USA, Europe).png" },
}

-- Real cart labels for the per-game carts on slot's Ports shelf
-- (src/shelf/SlotCarts.lua): slot's own art server, the same pictures slot
-- puts on the carts of its own games, by the US ROM's CRC (first release).
local LABEL_BASE = "https://art.slot-cfw.fyi/"
local LABELS = {
  red = "GB/support-texture/9F7FDD53", blue = "GB/support-texture/D6DA8A1A",
  yellow = "GB/support-texture/7D527D62",
  gold = "GBC/support-texture/6BDE3C3E", silver = "GBC/support-texture/8AD48636",
  crystal = "GBC/support-texture/EE6F5188",
  firered = "GBA/support-texture/DD88761C", leafgreen = "GBA/support-texture/D69C96CC",
  ruby = "GBA/support-texture/F0815EE7", sapphire = "GBA/support-texture/554DEDC4",
  emerald = "GBA/support-texture/1F1C08FB",
}

local function urlEncode(s)
  return (s:gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end))
end

function BoxArt.url(version)
  local entry = NAMES[version]
  if not entry then return nil end
  return BASE .. entry[1] .. "/master/Named_Boxarts/" .. urlEncode(entry[2])
end

-- Absolute folder for the art: the portable game folder when there is one,
-- else LÖVE's save directory.
function BoxArt.dir()
  local ok, root = pcall(function() return require("src.import.CacheFs").root() end)
  if ok and type(root) == "string" and root ~= "" then
    return (root:gsub("/+$", "")) .. "/shelf_art"
  end
  return love.filesystem.getSaveDirectory() .. "/shelf_art"
end

function BoxArt.path(version)
  return BoxArt.dir() .. "/" .. version .. ".png"
end

function BoxArt.labelUrl(version)
  return LABELS[version] and (LABEL_BASE .. LABELS[version] .. ".webp") or nil
end

-- The cart label is kept as slot's server sends it (WebP): slot reads it.
function BoxArt.labelPath(version)
  return BoxArt.dir() .. "/" .. version .. "_label.webp"
end

-- Whether path holds a PNG or WebP picture.
function BoxArt.isImage(path)
  local f = io.open(path, "rb")
  if not f then return false end
  local head = f:read(12) or ""
  f:close()
  return head:sub(1, 8) == "\137PNG\r\n\26\n" or (head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "WEBP")
end

local PNG_MAGIC = "\137PNG\r\n\26\n"

-- The downloaded image for a game, or nil.
function BoxArt.load(version)
  local f = io.open(BoxArt.path(version), "rb")
  if not f then return nil end
  local bytes = f:read("*a")
  f:close()
  if not bytes or bytes:sub(1, 8) ~= PNG_MAGIC then return nil end
  local ok, img = pcall(function()
    local data = love.image.newImageData(love.filesystem.newFileData(bytes, version .. ".png"))
    local image = love.graphics.newImage(data)
    image:setFilter("linear", "linear")
    return image
  end)
  return ok and img or nil
end

-- Start one background thread that fetches every listed game's box art,
-- and the cart label of every game in labels (optional).  Returns the
-- channel it reports on ({ version=, ok=, err= } tables, then "done"; a
-- label's version reads "<version>@label"), or nil when there is nothing
-- to do or threads are unavailable.
function BoxArt.fetch(versions, labels)
  local jobs = {}
  for _, version in ipairs(versions) do
    local url = BoxArt.url(version)
    if url then jobs[#jobs + 1] = { version = version, url = url, path = BoxArt.path(version) } end
  end
  for _, version in ipairs(labels or {}) do
    local url = BoxArt.labelUrl(version)
    if url then
      jobs[#jobs + 1] = { version = version .. "@label", url = url, path = BoxArt.labelPath(version) }
    end
  end
  if #jobs == 0 or not (love.thread and love.thread.newThread) then return nil end
  local ok, thread = pcall(love.thread.newThread, "src/shelf/boxart_worker.lua")
  if not ok or not thread then return nil end
  local channel = love.thread.newChannel()
  local list = {}
  for i, job in ipairs(jobs) do
    list[i] = job.version .. "\t" .. job.url .. "\t" .. job.path
  end
  thread:start(channel, BoxArt.dir(), table.concat(list, "\n"))
  return channel, thread
end

BoxArt.PNG_MAGIC = PNG_MAGIC
BoxArt.NAMES = NAMES
BoxArt.LABELS = LABELS

return BoxArt
