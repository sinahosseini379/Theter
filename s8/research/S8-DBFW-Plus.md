# DBFW+ on the Galaxy S8

16 December 2026 · SM-G950F · BCM4361B0 · LineageOS 23.2

## Finding

The stock Samsung DBFW+ Link Loss setup examined here runs for classic BR/EDR. The BLE path skips it. No supported BLE control-message trace switch was found in the installed software. No DBFW+ command was sent.

## Evidence

- The installed libbt-vendor.so matched the [stock dump](https://github.com/leddaz-dump-stash/samsung_dreamlte_dump/blob/0f55ff8892ba01f11b7f71865a1c8c51d13759fa/system/vendor/lib64/libbt-vendor.so) by SHA-256 (c6e3e4d6109de45eaa6aa2cc528e1d62b0483c4c42099bde396eb71fb3051c03). The Samsung Link Loss logic was identified separately in [libbluetooth.so](https://github.com/leddaz-dump-stash/samsung_dreamlte_dump/blob/0f55ff8892ba01f11b7f71865a1c8c51d13759fa/system/lib64/libbluetooth.so), the third-party stock image reference described in [the event study](S8-Event76.md).
- In that reference, the btm_acl_created diagnostic uses the transport argument at 0x278a28. The same value is compared to 1 at 0x278d60. Other transports jump to 0x278de0, bypassing both the capability check and the DBFW+ Link Loss setup. [Android transport definitions](https://android.googlesource.com/platform/system/bt/+/1f118853c585488577a1d929014973a6a9a04064/stack/include/bt_types.h) assign 1 to BR/EDR and 2 to LE.
- No DBFW+ markers were found in the installed Bluetooth JNI library, vendor library, HAL service, inspected init files or Bluetooth properties. Android reported binary debug support but no Bluetooth Quality Report support. String searches cannot exclude undocumented controller features.
- The available UART ring contained nine LE creation commands, eight timeout disconnects and eight 0x76 LE supervision reports with zero LMP_cmd fields. No DBFW+ command was observed. This is a buffer snapshot and may overlap earlier samples. It does not identify which LL operation remained pending.
- No radio settings, ROM or firmware changed. Shell superuser was revoked, uid 2000 and unavailable su verified. SELinux remained enforcing.

For the next measurement, capture both directions over the air before the Mac test peripheral connects through at least 50 seconds. Correlate with [Mac-side timings](S8-Controller-Trace.md) and check capture loss before inferring a missing response.
