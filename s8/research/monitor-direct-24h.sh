#!/system/bin/sh
# Run in a new directory on a test phone. See S8-v41-Direct.md.
[ "$1" = "--temporarily-disable-wifi" ] || exit 64
umask 077
cd "${0%/*}" || exit 1
[ ! -e samples ] && [ ! -e meta ] && [ ! -e restore-wifi ] || exit 65
now(){ cut -d. -f1 /proc/uptime; }
stamp(){ echo "$(date +%s.%3N) $(cut -d' ' -f1 /proc/uptime)"; }
debug(){ timeout 7 am broadcast -n app.tether.android.s8/app.tether.link.DebugReceiver -a app.tether.DEBUG --es cmd "$1" | tail -1; }
probe(){
  t=$(stamp)
  result=$(debug ext_echo |grep -Eo 'sent [0-9]+, answered [0-9]+|rtt [0-9]+ ms|via (tcp|l2cap|gatt)' |tr '\n' ' ')
  echo "$t -> $(stamp) $result" >> probes
  case "$result" in *'via l2cap'*|*'via gatt'*) return 0;; *) return 1;; esac
}
finish(){
  trap - EXIT INT TERM HUP
  for p in "$reader" "$filter";do [ -n "$p" ] && kill "$p" 2>/dev/null; done
  if [ -f restore-wifi ]; then svc wifi enable; sleep 2; fi
  echo "$(stamp) $outcome $(cmd wifi status|head -1)" >>samples
}
trap finish EXIT
trap 'outcome=interrupted; exit 1' INT TERM HUP
outcome=failed
listen(){
  (echo $BASHPID > readerpid; exec logcat -b main -T 1 -v epoch -e '^link (up via (tcp|l2cap|gatt) |closed \((tcp|l2cap|gatt)\):)' -s Tether:I) |
  (while read -r ts pid tid pr tag colon word action rest; do
      case "$action $rest" in
      'up via l2cap '*|'up via gatt '*|'up via tcp '*) kind=${rest#via }; kind=${kind%% *}; state=up;;
      'closed (l2cap):'*|'closed (gatt):'*|'closed (tcp):'*) kind=$(echo "$rest" |cut -d")" -f1|cut -c2-); state=closed;;
      *) continue;;
      esac
      echo "$ts $pid $state $kind" >>events
      [ "$state" = up ] && touch check
  done) &
  filter=$!
  sleep 1
  reader=$(cat readerpid)
  [ -n "$reader" ] && [ "$reader" != "$$" ] || { reader=''; exit 2; }
  echo "$(stamp) reader $reader $filter" >>samples
}

listen
sleep 1
kill -0 "$reader" && kill -0 "$filter" || exit 3
[ "$(dumpsys telephony.registry|grep -c mCallState=0)" = 2 ] || exit 4
if [ "$(settings get global wifi_on)" = 1 ]; then
  touch restore-wifi || exit 6
  svc wifi disable
fi
sleep 2
cmd wifi status | grep -q 'Wifi is disabled' || exit 7
echo "$(stamp) setup $(cmd wifi status|head -1)" >>samples
limit=$(($(now)+300))
while ! probe;do
  [ "$(now)" -lt "$limit" ] || exit 5
  sleep 4
done
start=$(now)
end=$((start+86400))
echo "$(date +%s) $start $end $$ $(cat /proc/sys/kernel/random/boot_id)" >meta
next=$start
ping=$((start+600))
while :;do
  tick=$(now)
  [ "$tick" -lt "$end" ] || break
  if ! kill -0 "$reader" || ! kill -0 "$filter";then
    kill "$reader" "$filter" 2>/dev/null
    listen
  fi
  if [ "$tick" -ge "$next" ];then
    st=$(debug state | grep -Eo '"transport":"(l2cap|gatt|tcp)"|"direct":\{[^}]*\}'|tr '\n' ' ')
    bt=$(timeout 8 dumpsys bluetooth_manager |awk '/^  state: /{print $2} /Bluetooth crashed [0-9]/{print "crashes=" $3} /hci_revision:/{print $2}'|tr '\n' ' ')
    echo "$(stamp) pid=$(pidof app.tether.android.s8) wifi=$(settings get global wifi_on) $bt $st" >>samples
    next=$((tick+120))
  fi
  if [ -f check ] || [ "$tick" -ge "$ping" ];then
    [ ! -f check ] || mv -f check checked
    if probe;then ping=$((tick+600));else ping=$((tick+60));fi
  fi
  left=$((end-$(now)))
  [ "$left" -gt 0 ] || break
  [ "$left" -lt 3 ] || left=3
  sleep "$left"
done
outcome=done
