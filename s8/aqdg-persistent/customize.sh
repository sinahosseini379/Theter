[ "$KSU" = true ] || abort "KernelSU required"
[ "$(getprop ro.product.model)" = SM-G950F ] && [ "$(getprop ro.build.version.incremental)" = 1793040088 ] || abort "Unexpected device or build"
[ "$(sha256sum /vendor/firmware/bcm4361B0_semco.hcd | cut -d' ' -f1)" = 343fb252959cf643dde61e16967aaeea82012301b5033262cb3547a8736d5a92 ] || abort "Unexpected firmware"
[ "$(sha256sum "$MODPATH/patch.hcd" | cut -d' ' -f1)" = e7994a462bdf8c1a9a8453e537cc216aafdd519d6a93711db812ba22cf76957c ] || abort "Patch mismatch"

set_perm_recursive "$MODPATH" 0 0 0755 0644
for f in service.sh apply.sh; do set_perm "$MODPATH/$f" 0 0 0755; done
export MODULE_HOT_INSTALL_REQUEST=true
