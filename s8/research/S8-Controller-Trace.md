# Galaxy S8 controller trace investigation

16 December 2026, Tehran time. Galaxy S8 SM-G950F central, Mac BLECheck peripheral. The Apple Bluetooth logging profile was enabled. The sysdiagnose Bluetooth trace contained 17,192 records from 14:39:08.131 through 14:55:27.337. Only test links identified by the S8 controller version and test time window were analyzed for timing.

| Mac remote version success | Handle | Parameter request (s) | Update completed (s) | LL timeout (s) |
|---|---|---:|---:|---:|
| 14:48:55.900 | 0x51 | 1.573 | 1.786 | 40.000 |
| 14:49:42.660 | 0x4A | 1.294 | 1.523 | 40.002 |
| 14:50:30.390 | 0x5A | 1.876 | 2.107 | 40.002 |
| 14:51:24.286 | 0x4E | 2.081 | 2.450 | 40.001 |
| 14:52:11.372 | 0x41 | 1.444 | 1.651 | 40.001 |

Times are relative to the Mac's successful Remote Version Information Complete event. Each link also had a successful LE Read Remote Used Features Complete. On each matching handle, LE subevent 0x06 was answered by HCI command 0x2020, then LE Connection Update Complete (0x03) reported status 0, interval 45 ms, latency 0 and supervision timeout 5 s. All five ended with 0x22. Unlike the two prior captures, this sample shows the completed update explicitly. This argues against an outstanding connection parameter request as the trigger.

Excluded a local termination (0x44, explicit HCI Disconnect, 0x16) and an incomplete link (0x49). The timestamp reference does not identify which LL procedure timed out.

## Controller-level evidence

Apple's archive had BluetoothTraceFile.pklg and Bluetooth status information. No separate identifiable BLE LL control trace was found. PacketLogger did not identify an unanswered LL opcode in the vendor events. The Android controller reports debug_logging_supported=1 and bluetooth_quality_report_support=0. The prior Android HCI snapshot showed vendor subevent 0x76 at disconnect, not the Android controller debug subevent 0x57. Direct access to the Bluetooth log directory and UART log was denied to the unprivileged shell. A debug capability does not establish that the controller exports LL messages.

No separate USB sniffer was attached. To distinguish LL procedures, start an over-the-air capture before connection and follow the Mac test peripheral for at least 50 seconds. Inspect both directions for unanswered LL control PDUs and check for capture loss before attributing blame.

[Android HCI requirements](https://source.android.com/docs/core/connect/bluetooth/hci_requirements) · [Bluetooth LL timer](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/low-energy-controller/link-layer-specification.html) · [Nordic supported hardware](https://docs-be.nordicsemi.com/bundle/nrfutil_ble_sniffer_pdf/raw/resource/enus/nRF_Sniffer_BLE_UG_v4.0.0.pdf#page=5)
