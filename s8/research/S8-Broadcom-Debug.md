# SM-G950F controller diagnostics · 16 December 2026

The running Bluetooth service reported vendor capability version 96, debug_logging_supported = 1 and bluetooth_quality_report_support = 0. The BQR queue was empty. The UART proc directory exposed only a read-only log. No vendor trace control was found in the inspected kernel, service shell commands or vendor settings.

The [Android HCI specification](https://source.android.com/docs/core/connect/bluetooth/hci_requirements) separates binary controller snapshots (OCF 0x15B, event 0x57) from BQR LMP/LL tracing (bit 16, event 0x58, report 0x11). The [LineageOS 23.2 adapter](https://github.com/LineageOS/android_packages_modules_Bluetooth/blob/lineage-23.2/framework/java/android/bluetooth/BluetoothAdapter.java) reserves 0x150–0x15F except 0x153 in its vendor command API. No snapshot was requested and no new trace was enabled.

## Existing UART ring

| Vendor 0x76 time (s) | Disconnect 0x08 time (s) | Gap (µs) |
|---:|---:|---:|
| 52378.137512 | 52378.138093 | 581 |
| 52423.472826 | 52423.473641 | 815 |
| 52477.888243 | 52477.888944 | 701 |
| 52523.398595 | 52523.399306 | 711 |
| 52568.838978 | 52568.839635 | 657 |

These are host UART timestamps, not radio timing. All five observed vendor events had a parameter length of 19. A separate 0x3E connection failure was excluded. No validated decoder for this firmware was found. The observations cannot identify an unanswered LL opcode or its direction. A capture from before connection establishment through loss with a compatible BLE radio sniffer would be the next measurement.

Shell superuser was revoked and su became unavailable. SELinux remained enforcing. No firmware, pairing or Bluetooth setting was changed.
