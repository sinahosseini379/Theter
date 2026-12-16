#!/system/bin/sh
export PATH=/system/bin:/system/xbin:/vendor/bin
umask 077
cd "${0%/*}" || exit 1
dir=$PWD
live=/data/adb/modules/tether_s8_aqdg24
fw=/vendor/firmware/bcm4361B0_semco.hcd
tmp=/dev/tether-aqdg24.hcd
orig=343fb252959cf643dde61e16967aaeea82012301b5033262cb3547a8736d5a92
old=e7994a462bdf8c1a9a8453e537cc216aafdd519d6a93711db812ba22cf76957c
file_digest(){ sha256sum "$1" |cut -d' ' -f1; }

note(){ echo "$(date '+%F %T') $*" >> status.log; }
enabled(){ [ -e module.prop ] && [ ! -e disable ] && [ ! -e remove ]; }
idle(){
  calls=$(dumpsys telephony.registry | grep -E '^[[:space:]]*mCallState=')
  echo "$calls" | grep -q 'mCallState=0$' &&
  ! echo "$calls" | grep -qv 'mCallState=0$' &&
  dumpsys audio | grep -q 'Actual mode = MODE_NORMAL'
}
wait_idle(){
  while [ "$(settings get global bluetooth_on 2>/dev/null)" = 1 ] && ! idle; do
    [ "$1" = restore ] || enabled || return 1
    sleep 20
  done
}
rev(){ dumpsys bluetooth_manager | awk '/hci_revision:/{print $2;exit}'; }
cycle(){
  case "$(settings get global bluetooth_on 2>/dev/null)" in
    1) ;;
    0|2) return 0;;
    *) note 'Cannot query Bluetooth state';return 1;;
  esac
  note "Restart Bluetooth for $1"
  cmd bluetooth_manager disable >/dev/null 2>&1 || return 1
  sleep 7
  cmd bluetooth_manager enable >/dev/null 2>&1 || { sleep 4; cmd bluetooth_manager enable >/dev/null 2>&1 || return 1; }
  for i in 1 2 3 4 5 6; do
    sleep 4
    [ "$(rev)" = "$1" ] && return 0
  done
  return 1
}
[ "$(getprop ro.product.model)" = SM-G950F ] || exit 1
[ "$(getprop ro.build.version.incremental)" = 1793040088 ] || exit 1
flock -n 9 || exit 0
while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 5; done
enabled || exit 0
if [ -e loading ]; then
  note "Previous load interrupted; keeping stock"
  rm -f loading
  touch disable
  exit 1
fi
if [ "$(stat -c %s status.log 2>/dev/null || echo 0)" -gt 32768 ]; then mv -f status.log previous.log; fi
for n in 1 2 3 4 5 6 7 8 9 10; do
  case "$(settings get global bluetooth_on 2>/dev/null)" in 0|1|2) break;; esac
  sleep 3
done
[ "$(file_digest "$fw")" = "$orig" ] && [ "$(file_digest patch.hcd)" = "$old" ] || exit 1
[ "$(readlink /proc/self/ns/mnt)" = "$(readlink /proc/1/ns/mnt)" ] || exit 1
if [ -e "$tmp" ];then note 'Temporary path occupied';exit 1;fi
wait_idle start || exit 0
enabled || exit 0
( set -C; cat patch.hcd > "$tmp" ) || exit 1
chmod 0444 "$tmp" && chcon u:object_r:vendor_firmware_file:s0 "$tmp" && [ "$(file_digest "$tmp")" = "$old" ] || { rm -f "$tmp"; exit 1; }
mount -o bind "$tmp" "$fw" || { rm -f "$tmp"; note "Bind failed"; exit 1; }
touch loading
if [ "$(file_digest "$fw")" = "$old" ] && enabled && cycle 0xd2; then
  rm -f loading
  note "AQDG mounted, HCI $(rev) (empty if off)"
  exit 0
fi
note "AQDG failed, reverting"
touch disable
rm -f loading
umount "$fw" || { note "Reboot required"; exit 1; }
rm -f "$tmp"
[ "$(file_digest "$fw")" = "$orig" ] || exit 1
wait_idle restore
cycle 0x195 && note "Original restored or adapter off"
exit 1
