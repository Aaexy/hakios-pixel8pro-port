#!/system/bin/sh
# hakios-ios.sh -- start HakiOS (iOS) once, from Android, on a Pixel 8 Pro (husky). Run as root (Magisk).
#
#   hakios-ios.sh status    read only: the slots, what the other slot holds, whether "boot" would go ahead
#   hakios-ios.sh boot      the other slot made active for ONE start, then a restart into it
#
# How (2026-12-12): HakiOS lives in the slot Android does not use -- its boot partition holds HakiOS's boot image
# (U-Boot, the loader and the kernel), its bootloader partitions the SAME bootloader as Android's slot. "boot" marks
# that slot active with ONE try and not successful, the way Android's own boot control HAL marks a slot active
# (devinfo, 128 bytes: magic "DEVI", version >= 3.3; at byte 48 four bytes a slot: the tries left, then a flags byte
# -- bit 0 unbootable, bit 1 successful, bit 2 active, bit 3 fastboot_ok; then the UFS boot logical unit through the
# kernel's boot_lun_enabled, "1" for slot a and "2" for slot b) -- except that the HAL gives 3 tries and this gives 1.
# HakiOS never marks its slot successful, so the start after it finds no try left and the bootloader goes back to
# Android's slot by itself: any restart of iOS (or holding the power key) lands in Android again.
#
# NOT YET TRIED ON THE PHONE. What it refuses, before writing anything:
#   - the other slot's bootloader (bl1 pbl bl2 abl bl31 tzsw gsa gsa_bl1 ldfw dpm) not byte for byte Android's: a
#     different (older) bootloader there could refuse to start -- or worse, with anti-rollback. Flash the same
#     bootloader to the other slot first, from the computer (README.md);
#   - the other slot's boot partition not HakiOS's image;
#   - devinfo not version 3.3 or later, or the current slot not the active one;
#   - an Android update in progress (virtual A/B snapshots in /metadata/ota).
set -u
PATH=/system/bin:/system/xbin:$PATH
BN=/dev/block/by-name
LOADERS="bl1 pbl bl2 abl bl31 tzsw gsa gsa_bl1 ldfw dpm"

die() { echo "hakios-ios: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "root needed (Magisk)"

cur=$(getprop ro.boot.slot_suffix)
case "$cur" in
	_a) other=_b; oidx=1; cidx=0; lun=2 ;;
	_b) other=_a; oidx=0; cidx=1; lun=1 ;;
	*) die "ro.boot.slot_suffix is '$cur': not an A/B phone as expected" ;;
esac

byte() { dd if=$BN/devinfo bs=1 skip=$1 count=1 2>/dev/null | od -An -tu1 | tr -d ' '; }

devinfo_ok() {
	[ "$(dd if=$BN/devinfo bs=1 count=4 2>/dev/null)" = DEVI ] || return 1
	maj=$(( $(byte 4) + 256 * $(byte 5) )); min=$(( $(byte 6) + 256 * $(byte 7) ))
	[ $(( maj * 65536 + min )) -ge $(( 3 * 65536 + 3 )) ]
}

slot_line() {	# $1: 0 or 1
	r=$(byte $((48 + 4 * $1))); f=$(byte $((49 + 4 * $1)))
	echo "tries $r, unbootable $((f & 1)), successful $((f >> 1 & 1)), active $((f >> 2 & 1)), fastboot_ok $((f >> 3 & 1))"
}

# how long each piece of a known bootloader is (its factory image's pieces): a slot flashed with it keeps what the
# partition held before past that length -- tzsw is 20 MB, its image 8.3 MB -- so two slots with the same bootloader
# differ there. For a bootloader not listed here, whole partitions are compared.
piece_len() {
	case "$(getprop ro.boot.bootloader):$1" in
	ripcurrent-17.0-16433839:bl1) echo 16384 ;;
	ripcurrent-17.0-16433839:pbl) echo 49152 ;;
	ripcurrent-17.0-16433839:bl2) echo 536576 ;;
	ripcurrent-17.0-16433839:abl) echo 1896448 ;;
	ripcurrent-17.0-16433839:bl31) echo 114688 ;;
	ripcurrent-17.0-16433839:tzsw) echo 8318976 ;;
	ripcurrent-17.0-16433839:gsa) echo 413696 ;;
	ripcurrent-17.0-16433839:gsa_bl1) echo 32768 ;;
	ripcurrent-17.0-16433839:ldfw) echo 2392064 ;;
	*) echo 0 ;;
	esac
}

sum() {	# $1 the partition, $2 the piece's name (its known length, if any)
	n=$(piece_len "${2:-}")
	if [ "$n" -gt 0 ]; then head -c "$n" "$1" 2>/dev/null | sha256sum | cut -c1-16
	else sha256sum "$1" 2>/dev/null | cut -c1-16; fi
}

problems=""
note() { problems="$problems
  - $*"; }

check() {
	devinfo_ok || note "devinfo is not version 3.3 or later (magic DEVI): its layout is not the one this knows"
	f=$(byte $((49 + 4 * cidx)))
	[ $((f >> 2 & 1)) = 1 ] || note "the running slot ($cur) is not marked active in devinfo"
	for p in $LOADERS; do
		[ -e $BN/$p$cur ] && [ -e $BN/$p$other ] || { note "no $p$cur / $p$other"; continue; }
		[ "$(sum $BN/$p$cur $p)" = "$(sum $BN/$p$other $p)" ] || note "$p$other differs from $p$cur (the other slot's bootloader is not Android's)"
	done
	dd if=$BN/boot$other bs=1 count=8 2>/dev/null | grep -q 'ANDROID!' || note "boot$other is not a boot image"
	dd if=$BN/boot$other bs=1048576 count=8 2>/dev/null | grep -a -q oosexgang || note "boot$other is not HakiOS's image (no U-Boot of HakiOS in it)"
	[ -z "$(ls /metadata/ota/snapshots 2>/dev/null)" ] || note "an Android update is in progress (/metadata/ota/snapshots): finish it first"
	bootdev=$(getprop ro.boot.bootdevice)
	lunfile=/sys/devices/platform/$bootdev/pixel/boot_lun_enabled
	[ -e "$lunfile" ] || lunfile=/sys/devices/platform/$bootdev/attributes/boot_lun_enabled
	[ -e "$lunfile" ] || note "no boot_lun_enabled for $bootdev"
}

case "${1:-status}" in
status)
	echo "running: slot $cur (bootloader $(getprop ro.boot.bootloader)); HakiOS's slot would be $other"
	devinfo_ok && { echo "devinfo slot a: $(slot_line 0)"; echo "devinfo slot b: $(slot_line 1)"; }
	for p in $LOADERS dram_train gcf; do
		echo "  $p: $cur $(sum $BN/$p$cur $p)  $other $(sum $BN/$p$other $p)"
	done
	check
	if [ -n "$problems" ]; then echo "boot would be REFUSED:$problems"; exit 1; fi
	echo "boot would go ahead"
	;;
boot)
	check
	[ -z "$problems" ] || die "refused, nothing written:$problems"
	# the other slot: one try, not successful, not unbootable, active (fastboot_ok 0, as the HAL does)
	keep=$(byte $((49 + 4 * cidx)))
	printf "\\001\\004" | dd of=$BN/devinfo bs=1 seek=$((48 + 4 * oidx)) count=2 conv=notrunc,fsync 2>/dev/null ||
		die "devinfo not written"
	# the running slot: no longer active, the rest as it is
	printf "\\$(printf %o $((keep & ~4)))" | dd of=$BN/devinfo bs=1 seek=$((49 + 4 * cidx)) count=1 conv=notrunc,fsync 2>/dev/null ||
		die "devinfo half written: run 'bootctl set-active-boot-slot $cidx' or fastboot set_active to undo"
	echo $lun > "$lunfile" || die "boot LUN not set: devinfo says $other, the bootloader LU still $cur's -- undo with fastboot set_active"
	sync
	echo "slot $other active for one start: restarting into HakiOS"
	sleep 1
	reboot
	;;
*)
	die "usage: hakios-ios.sh status|boot"
	;;
esac
