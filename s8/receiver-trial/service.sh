#!/system/bin/sh
cd "${0%/*}" || exit 1
[ "$(getprop ro.product.model)" = SM-G950F ] && [ "$(getprop ro.build.version.sdk)" = 36 ] || exit 1
grep -q Exynos8895-Madera /proc/asound/cards || exit 1
umask 077
for attempt in 1 2 3 4 5; do
  [ ! -e disable ] && [ ! -e remove ] || exit 0
  ./receiver serve > status 2>&1 && exit 0
  sleep 1
done
