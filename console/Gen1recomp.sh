#!/bin/bash
# gen1recomp — Anbernic RG34XXSP stock OS / PortMaster launcher
# Uses SHDIR-relative paths so stock firmware finds the game folder.

export HOME="${HOME:-/root}"
# marghost fork: remove the # below to time the start-up, written to
# gen1recomp/conf/love/pokemon-love2d/boot_timing.txt (src/shelf/BootTiming.lua)
# export POKEPORT_BOOT_TIMING=1
# The script's own steps go in too: "<uptime> <step>;" pairs, from /proc/uptime
boot_stage() {
  [ "${POKEPORT_BOOT_TIMING:-}" = "1" ] || return 0
  POKEPORT_BOOT_STAGES="${POKEPORT_BOOT_STAGES:-}$(cut -d' ' -f1 /proc/uptime 2>/dev/null) $1;"
  export POKEPORT_BOOT_STAGES
}
boot_stage "script start"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
elif [ -d "/mnt/mmc/Roms/PORTS/PortMaster" ]; then
  controlfolder="/mnt/mmc/Roms/PORTS/PortMaster"
elif [ -d "/mnt/sdcard/Roms/PORTS/PortMaster" ]; then
  controlfolder="/mnt/sdcard/Roms/PORTS/PortMaster"
elif [ -d "/roms/ports/PortMaster" ]; then
  controlfolder="/roms/ports/PortMaster"
else
  controlfolder="/roms/PORTS/PortMaster"
fi

SHDIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
boot_stage "PortMaster found"
source "$controlfolder/control.txt"
boot_stage "control.txt read"
get_controls
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
boot_stage "controls ready"

GAMEDIR="$SHDIR/gen1recomp"
# Anbernic stock keeps the launcher and the game folder side by side, so the
# SHDIR-relative path above is correct there and is tried first.
#
# Other firmwares (muOS, and PortMaster's layout on several devices) keep
# launcher scripts and port data in SEPARATE trees -- scripts under roms/ports,
# data under ports -- so the sibling folder holds no game.
#
# Probe for the BINARY, not the directory: on a split layout this script has
# usually already created "$SHDIR/gen1recomp/conf" and log.txt on an earlier
# failed run (see mkdir/tee below), so an existence test matches a decoy of our
# own making. Stock is unaffected -- its sibling holds the real binary and wins
# on the first test.
if [ ! -f "$GAMEDIR/bin/love.aarch64" ]; then
  for candidate in "/$directory/ports/gen1recomp" \
                   "/mnt/sdcard/ports/gen1recomp" \
                   "/mnt/mmc/ports/gen1recomp" \
                   "/roms/ports/gen1recomp"; do
    if [ -f "$candidate/bin/love.aarch64" ]; then GAMEDIR="$candidate"; break; fi
  done
fi
CONFDIR="$GAMEDIR/conf"
mkdir -p "$CONFDIR"
# marghost fork: a fresh boot timing log for this launch (LOVE appends to it)
if [ "${POKEPORT_BOOT_TIMING:-}" = "1" ]; then
  mkdir -p "$CONFDIR/love/pokemon-love2d"
  : > "$CONFDIR/love/pokemon-love2d/boot_timing.txt"
fi

cd "$GAMEDIR" || exit 1
> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
boot_stage "log.txt ready"

export XDG_DATA_HOME="$CONFDIR"
export XDG_CONFIG_HOME="$CONFDIR"
# Release-target marker for the self-updater: a full-package fallback here must
# offer gen1recomp-<v>-rg34xxsp-stockos64-mod.zip, never a desktop package.
export POKEPORT_RG34XXSP=1
# marghost fork: the slot shelf replaces stock code, so the in-app updater is off
export POKEPORT_PORTMASTER_MANAGED=1
# marghost fork: the shelf switches Wi-Fi on with this helper when a cart
# still needs its box art (slot turns the radio off while a port runs)
export POKEPORT_SHELF_WIFI="$GAMEDIR/shelf_wifi.sh"
# marghost fork: full-screen loading picture as the game starts (src/shelf/BootSplash.lua)
export POKEPORT_BOOT_SPLASH=1
# marghost fork: a game with a save skips its intro + title and goes straight
# to CONTINUE; hold B while it loads to see the title (src/shelf/QuickResume.lua)
export POKEPORT_QUICK_RESUME=1
# marghost fork: remove the # below to log the MENU pause menu's button events
# to gen1recomp/conf/love/pokemon-love2d/pause_menu_log.txt (for debugging)
# export POKEPORT_PAUSE_LOG=1
export LD_LIBRARY_PATH="$GAMEDIR/libs.aarch64:${LD_LIBRARY_PATH:-}"
export SDL_GAMECONTROLLERCONFIG="${sdl_controllerconfig:-}"
# marghost fork: slot maps the pad by position (bottom button = SDL "a"),
# which puts the RG35XXSP's B on Game Boy A.  Swap a and b back so the
# buttons work as labelled in the game, the shelf and the original layout.
# Only under slot (its PortMaster files set CFW_NAME=slot): other firmwares
# keep their own pad map, untouched (not tested here).
if [ "${CFW_NAME:-}" = "slot" ]; then
  swapped="$(printf '%s\n' "$SDL_GAMECONTROLLERCONFIG" \
    | sed -e 's/,a:/,@SWAPA@:/' -e 's/,b:/,a:/' -e 's/,@SWAPA@:/,b:/')"
  [ -n "$swapped" ] && SDL_GAMECONTROLLERCONFIG="$swapped"
  echo "pad map: A/B swapped for slot"
fi
# marghost fork: SELECT+X screenshots go next to slot's own screenshots
# (src/shelf/Screenshot.lua); elsewhere they stay in the save folder
if [ "${CFW_NAME:-}" = "slot" ]; then
  export POKEPORT_SCREENSHOT_DIR="${SLOT_ROOT:-/mnt/sdcard}/Screenshots/PORTS/Gen1recomp"
  # marghost fork: the shelf puts a cart per imported game beside this
  # script, "Gen1recomp Red.sh" and so on (src/shelf/SlotCarts.lua); each
  # sets POKEPORT_GAME and runs this script, straight into that game
  export POKEPORT_SLOT_SCRIPT="$SHDIR/$(basename "$0")"
  [ -n "${POKEPORT_GAME:-}" ] && echo "game cart: $POKEPORT_GAME"
fi
export SDL_GAMECONTROLLERCONFIG
echo "pad map: $SDL_GAMECONTROLLERCONFIG"
# Mali / H700: prefer GLES where available
export LOVE_GRAPHICS_USE_OPENGLES="${LOVE_GRAPHICS_USE_OPENGLES:-1}"

$ESUDO chmod a+x ./bin/love.aarch64 2>/dev/null || chmod a+x ./bin/love.aarch64
$ESUDO chmod 666 /dev/uinput 2>/dev/null || true

if [ -n "${GPTOKEYB:-}" ]; then
  $GPTOKEYB "love.aarch64" &
fi
boot_stage "gptokeyb started"
if type pm_platform_helper >/dev/null 2>&1; then
  pm_platform_helper "$GAMEDIR/bin/love.aarch64"
fi
boot_stage "starting LOVE"

./bin/love.aarch64 "$GAMEDIR/lovegame"

if type pm_finish >/dev/null 2>&1; then
  pm_finish
else
  if [ -n "${ESUDO:-}" ]; then
    $ESUDO kill -9 $(pidof gptokeyb) 2>/dev/null || true
  else
    kill -9 $(pidof gptokeyb) 2>/dev/null || true
  fi
fi
