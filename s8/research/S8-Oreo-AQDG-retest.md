# Galaxy S8 firmware comparison

16 December 2026, Tehran. SM-G950F on LineageOS. Only the Semco E32 firmware was changed in RAM through KernelSU. Kernel, vendor loader and Tether builds stayed constant. The iPhone stayed on Link for Oreo. The longer AQDG run included a locked interval.

## Android 8 reference

[CRJD dump](https://github.com/AndroidBlobs/vendor_samsung_dreamlte/blob/3879b07e1f4286f35237fc0a3a6de20f6b98ac69/proprietary/vendor/firmware/bcm4361B0_V0278.0327_semco.hcd) and [second repository](https://github.com/travismills82/vendor_samsung_universal8895-common/blob/caa4af92ee1a8976b587dacb5dfc073da38340b2/proprietary/vendor/firmware/bcm4361B0_V0278.0327_semco.hcd) matched byte for byte. No independent Samsung signature verification. Dream E32 ANT1 0278.0327, 135183 bytes, SHA-256 b7cb8d86c8868fc7ce7c6c37b257f608429c8be298417d8dfcdbb85d07b777c4.

HCI revision 0x0147. Tether status 8 at 22:13:57.432, 22:14:42.918 and 22:15:28.355. Two complete UART pairs measured 45.086 and 45.084 seconds with reason 0x08. Reverted to 0x0195 before testing AQDG.

## Android 7 AQDG

See S8-AQDG-comparison.json for provenance. HCI revision 0x00D2. One initial establishment failure 0x3E. Established at 22:16:56.532 and disconnected during planned rollback at 22:23:57.893, duration 421.361 seconds. No intermediate disconnect, unconfirmed wake or setup expiry observed. Owner confirmed locking around 22:19:15. No simulated calls or SMS used.

Matched BLE receipts in local time

22:16:59.413, 22:18:58.215, 22:18:58.286, 22:19:22.761, 22:19:23.018, 22:20:38.432, 22:20:38.775, 22:22:22.815, 22:22:23.113, 22:23:16.405, 22:23:16.701, 22:23:42.453, 22:23:42.576, 22:23:53.997

## Local termination

During the initial intentional radio shutdown the UART recorded HCI Disconnect 0x0406 at 72888.984971 and Disconnection Complete 0x16 at 72888.987719. At final rollback Android reported GATT_CONN_TERMINATE_LOCAL_HOST at 22:23:57.873 and Tether saw decimal 22. The [Bluetooth error definition](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v7.0/out/en/architecture%2C-change-history%2C-and-conventions/controller-error-codes.html) identifies local termination. It does not identify which local component initiated the earlier 111.553 s loss. The earlier setup expiry preceded the radio loss by about five seconds. ReverseWake closes failed setups and unconfirmed wakes. No conclusive earlier sender trace exists.

Both temporary mounts and files were removed. Original SHA-256 343fb252959cf643dde61e16967aaeea82012301b5033262cb3547a8736d5a92 and revision 0x0195 restored. Shell access revoked, SELinux enforcing. Tether receipt confirmed at 22:25:00.507. One successful seven-minute run cannot establish long-term reliability.
