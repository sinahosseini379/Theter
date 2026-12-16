#!/system/bin/sh
cd "${0%/*}" || exit 1
/system/bin/nohup /system/bin/setsid /system/bin/sh "$PWD/apply.sh" 9>lock </dev/null >/dev/null 2>&1 &
