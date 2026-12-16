[ "$KSU" = true ] || abort "KernelSU required"
[ "$(getprop ro.product.model)" = SM-G950F ] && [ "$(getprop ro.build.version.sdk)" = 36 ] || abort "Unexpected device"
grep -q Exynos8895-Madera /proc/asound/cards || abort "Unexpected codec"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/receiver" 0 0 0700
set_perm "$MODPATH/service.sh" 0 0 0700
export MODULE_HOT_INSTALL_REQUEST=true
