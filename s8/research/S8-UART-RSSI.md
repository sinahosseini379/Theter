# Galaxy S8 Bluetooth UART and RSSI test

16 December 2026, Tehran time. Galaxy S8 SM-G950F, LineageOS 23.2, Tether reverse BLE link to iPhone. The Android UART ring was filtered for HCI events and read RSSI command timestamps. No raw Bluetooth payloads are included here.

## Timing

| Android ACL start | Duration (s) | RSSI commands seen in final 45 s | Largest observed gap from first command to disconnect (s) | Reason |
|---|---:|---:|---:|---|
| 15:14:50.934 | 45.078 | 0 | — | 0x08 |
| 15:15:36.453 | 45.076 | 0 | — | 0x08 |
| 15:16:22.190 | 45.075 | 84 | 0.513 | 0x08 |
| 15:17:07.933 | 45.050 | 81 | 1.010 | 0x08 |
| 15:17:53.265 | 45.070 | 58 | 13.038 | 0x08 |

BLECheck joined the link after connection setup and service discovery. The last run was partial because the timer expired. The UART buffer may omit records. Counts describe requests observed, not successful replies. Frequent host traffic did not prevent the loss. This test cannot exclude an issue during the first seconds of setup or establish the radio controller's sleep state. The platform device reported runtime PM unsupported. Vendor event 0x76 immediately preceded disconnects with no verified decoding for the outstanding LL procedure. The live Semco file SHA-256 matched the earlier Samsung G950FXXUCDVG4 comparison (343fb252959cf643dde61e16967aaeea82012301b5033262cb3547a8736d5a92).

## Final state

The official upstream manager build 32763 (dc37f2cf, UAPI 6) replaced 32767 with user approval. Manager artifact SHA-256 matched GitHub Actions run 48559248751 and APK signing certificate matched the previous official manager. Shell temporarily ran with UID 0. BLECheck was removed, Shell superuser was switched off and verified by UID 2000 and unavailable su. SELinux remained enforcing. Tether process 7696 remained running. No kernel or firmware was flashed. No permanent fix was established.
