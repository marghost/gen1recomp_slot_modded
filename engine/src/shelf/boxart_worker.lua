-- SPDX-License-Identifier: GPL-3.0-or-later
-- Background downloads for src/shelf/BoxArt.lua (gen1recomp_slot_modded).
-- Runs on a love.thread so a slow or missing network never stalls the shelf.
-- Arguments: the result channel, the art folder, and one job per line:
-- "<version>\t<url>\t<absolute path>".

require("love.filesystem")
require("love.system")
require("love.timer")

local channel, dir, list = ...

local HostShell = require("src.core.HostShell")
local PNG_MAGIC = "\137PNG\r\n\26\n"

local function report(version, ok, err)
  channel:push({ version = version, ok = ok, err = err })
end

-- PNG box art, or a WebP cart label from slot's art server
local function isImage(path)
  local f = io.open(path, "rb")
  if not f then return false end
  local head = f:read(12) or ""
  f:close()
  return head:sub(1, 8) == PNG_MAGIC or (head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "WEBP")
end

os.execute("mkdir -p " .. HostShell.quote(dir))

-- On slot the radio is off while a port runs.  The launch script names a
-- helper (POKEPORT_SHELF_WIFI) that brings Wi-Fi up the way slot does;
-- exit 0 means it started it and "down" must follow, 10 means it was
-- already online.
local function exitCode(rc)
  if type(rc) ~= "number" then return rc and 0 or 1 end
  if rc > 255 then return math.floor(rc / 256) end
  return rc
end

local wifi = os.getenv("POKEPORT_SHELF_WIFI")
local startedWifi = false
if wifi and wifi ~= "" then
  local code = exitCode(os.execute("sh " .. HostShell.quote(wifi) .. " up"))
  startedWifi = code == 0
  if code ~= 0 and code ~= 10 then
    for line in (list or ""):gmatch("[^\n]+") do
      local version = line:match("^([^\t]+)\t")
      if version then report(version, false, "no Wi-Fi") end
    end
    channel:push("done")
    return
  end
end

for line in (list or ""):gmatch("[^\n]+") do
  local version, url, path = line:match("^([^\t]+)\t([^\t]+)\t(.+)$")
  if version then
    local tmp = path .. ".part"
    os.remove(tmp)
    local accept = url:match("%.webp$") and "image/webp" or "image/png"
    local ok, err = HostShell.httpDownload(url, tmp, "gen1recomp-shelf", accept, 45)
    if ok and isImage(tmp) then
      os.remove(path)
      local moved, moveErr = os.rename(tmp, path)
      report(version, moved and true or false, moved and nil or tostring(moveErr))
    else
      os.remove(tmp)
      report(version, false, tostring(err or "not a picture"))
    end
  end
end
if startedWifi then os.execute("sh " .. HostShell.quote(wifi) .. " down") end
channel:push("done")
