#!/system/bin/sh
umask 077
cd "${0%/*}" || exit 1
now(){ cut -d. -f1 /proc/uptime; }
start=$(now)
end=$((start+86400))
echo "$(date +%s) $start $end $$ $(cat /proc/sys/kernel/random/boot_id)" > meta
stopreader(){
 if [ -n "$reader" ] && [ "$(cat /proc/$reader/comm 2>/dev/null)" = logcat ];then kill "$reader"; wait "$reader" 2>/dev/null; fi
}
trap stopreader EXIT
trap 'exit 1' HUP INT TERM
next=$start
while :;do
 tick=$(now)
 if [ "$tick" -ge "$end" ];then break;fi
 if [ -f events ] && [ "$(stat -c %s events)" -gt 4194304 ]; then stopreader; reader=""; mv events events.$tick;fi
 if [ -z "$reader" ] || ! kill -0 "$reader" 2>/dev/null;then
  logcat -b main -T 1 -v epoch -e '^Reverse: (state [0-9]+ status [0-9]+|receipt subscription active|receipt matched|setup expired|unconfirmed wake, reconnecting|scanning|found|retrying verified peer|scan unavailable|scan error [0-9]+|services [0-9]+)$' -s Tether:I >>events &
  reader=$!
  echo "$(date +%s) $tick reader $reader" >> samples
 fi
 if [ "$tick" -ge "$next" ];then
  echo "$(date +%s) $tick pid=$(pidof app.tether.android.s8) $(timeout 8 dumpsys bluetooth_manager |awk '/^  state: /{print $2} /Bluetooth crashed [0-9]/{print "crashes=" $3} /hci_revision:/{print $2} /stack::gatt .*app.tether.android.s8/ && /GATT_CH_OPEN/{print "opened=" $2 "_" $3} /ch_state: GATT_CH_OPEN.*app.tether.android.s8/{print "open"}' |tr '\n' ' ')" >>samples
  next=$((tick+120))
 fi
 left=$((end-$(now)))
 [ "$left" -gt 0 ] || break
 [ "$left" -lt 20 ] || left=20
 sleep "$left"
done
stopreader
reader=''
echo "$(date +%s) $(now) done" >>samples
