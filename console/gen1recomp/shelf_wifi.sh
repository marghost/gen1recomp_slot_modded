#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Wi-Fi on demand for the slot shelf's box art (gen1recomp_slot_modded).
#
# slot lets the radio go while a port runs, so gen1recomp brings it up
# itself, only when a cart still has no box art, the same way slot does:
# slot's own System/slotlink.sh with the networks saved in Config/wifi.conf,
# then udhcpc for an address.
#
#   shelf_wifi.sh up    exit 0: started and online, call "down" when done
#                       exit 10: was already online, leave it alone
#                       exit 1: could not get online (stopped again)
#   shelf_wifi.sh down  stop what "up" started

# Use the console's own tools, not the libraries the game runs with.
unset LD_LIBRARY_PATH LD_PRELOAD
PATH="/usr/sbin:/sbin:/usr/bin:/bin:$PATH"

ROOT="${SLOT_ROOT:-/mnt/sdcard}"
LINK="$ROOT/System/slotlink.sh"
CONF="$ROOT/Config/wifi.conf"
CTRL="/var/run/wpa_supplicant"

have_ip() {
	ip -4 addr show wlan0 2>/dev/null | grep -q "inet "
}

associated() {
	wpa_cli -p "$CTRL" -i wlan0 status 2>/dev/null | grep -q "^wpa_state=COMPLETED"
}

case "${1:-}" in
up)
	if have_ip && associated; then
		echo "shelf wifi: already online"
		exit 10
	fi
	if [ ! -f "$LINK" ] || [ ! -f "$CONF" ]; then
		echo "shelf wifi: no slot Wi-Fi setup found"
		exit 1
	fi
	sh "$LINK" wifi start "$CONF" || { echo "shelf wifi: radio did not start"; exit 1; }
	n=0
	while ! associated && [ "$n" -lt 40 ]; do
		sleep 0.5
		n=$((n + 1))
	done
	if ! associated; then
		echo "shelf wifi: no saved network in range"
		sh "$LINK" wifi stop
		exit 1
	fi
	udhcpc -i wlan0 -q -n -t 5 -T 3 >/dev/null 2>&1
	if ! have_ip; then
		echo "shelf wifi: no address from the network"
		sh "$LINK" wifi stop
		exit 1
	fi
	echo "shelf wifi: online"
	exit 0
	;;
down)
	[ -f "$LINK" ] && sh "$LINK" wifi stop
	echo "shelf wifi: stopped"
	exit 0
	;;
*)
	echo "usage: shelf_wifi.sh up|down" >&2
	exit 2
	;;
esac
