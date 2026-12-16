# Direct Mac to Galaxy S8 BLE check

16 December 2026, Tehran time. Apple Additional Tools for Xcode 27.3, PacketLogger 26.0.0, macOS 27.3. The Mac advertised the BLECheck service. The SM-G950F connected as central and read the static test value. Tether remained running. Times are local to each host. Compare elapsed intervals within each host because the clocks differ.

| Mac remote version success | Mac disconnect reason 734 | Seconds from version callback | Android ACL lifetime in seconds |
|---|---|---:|---:|
| 01:12:44.475 | 01:13:24.477 | 40.002 | 45.045 |
| 01:13:31.636 | 01:14:11.638 | 40.002 | 45.053 |
| 01:14:22.831 | 01:15:02.834 | 40.003 | 45.057 |
| 01:15:09.467 | 01:15:49.470 | 40.003 | 45.031 |
| 01:15:56.357 | 01:16:36.359 | 40.002 | 45.069 |

The timing reference is a successful remote version callback. The timing alone does not implicate the version exchange. Android reported connection timeout 0x08. Apple status 734 is recorded as displayed without assuming a mapping to a particular HCI error.

## Packet capture

The PacketLogger GUI showed zero HCI packets. The Apple command-line recorder authenticated at 01:14:39 and ran for 105 seconds. PacketLogger decoded the 260-byte output as one end-of-recording note only. BluetoothReporter exported zero bytes. The table comes from macOS unified logs and Android ACL history. No control request can be identified from these records.

The original temporary capture folder was absent after the Mac restarted. The temporary BLECheck app was removed from Android. The installed PacketLogger app remains in Applications.

[Apple Bluetooth for macOS logging instructions](https://developer.apple.com/feedback-assistant/profiles-and-logs/) call for the logging profile and a reboot before reproduction. The profile expires after three days. Even a complete HCI trace may omit controller-to-controller link layer exchanges.
