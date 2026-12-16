# Samsung S8 event 0x76 investigation

16 December 2026 · SM-G950F · BCM4361B0 Semco · LineageOS 23.2

## How the format was identified

The [Samsung kernel driver](https://github.com/acroreiser/android_kernel_samsung_universal8895/blob/lineage-23.2/drivers/bluetooth/bcm43xx.c), [Broadcom Android library](https://github.com/LineageOS/android_hardware_broadcom_libbt/blob/lineage-23.2/src/hardware.c), [BlueZ](https://github.com/bluez/bluez/blob/master/monitor/broadcom.c) and [Wireshark](https://github.com/wireshark/wireshark/blob/master/epan/dissectors/packet-bthci_vendor_broadcom.c) reviewed did not supply a matching decoder.

The evidence comes from static inspection of the [stock G950FXXUCDVG4 Bluetooth library](https://github.com/leddaz-dump-stash/samsung_dreamlte_dump/blob/0f55ff8892ba01f11b7f71865a1c8c51d13759fa/system/lib64/libbluetooth.so) in a third-party system dump. SHA-256 16ec2af7410ffe4875de554c6775362292df68557211fe72a3b9d1a9109d4cfd. No downloaded code was executed. This is a reference decoder, not a published Broadcom specification. The S8 firmware patch matched the stock Semco patch in the earlier [comparison](S8-Bluetooth-comparison.json).

The HCI filter compares the first vendor parameter to 0x76 at virtual address 0x230c04. It reads another 18 bytes, indexes a six-entry status table at 0x4d7280 and uses a diagnostic format string at 0x3fc334. Index 1 points to LE_Link_Supervision_Timeout. Index 4 has the separate LE_LMP_Timeout label.

| Offset within 19 HCI parameters | Meaning inferred from Samsung logger |
|---|---|
| 0 | 0x76 |
| 1 | Status index |
| 2 | Connection handle byte |
| 3, 4 | Signed transmit power and RSSI |
| 5–14 | Channel map field |
| 15–18 | LMP_cmd bytes in logger order |

## Live UART findings

Eight distinct reports from 52477.888243 to 52796.516320 seconds shared status 01, handle byte 40, power 0d, and four zero LMP_cmd bytes. Each was followed by HCI Disconnection Complete for handle 0040 with reason 08. RSSI ranged from −77 to −56 dBm. The seven complete connection lifetimes in this window were 45.063, 45.065, 45.038, 45.056, 45.080, 45.091 and 45.170 seconds. The first start was outside the displayed sample. No radio payload or peer identifiers were saved.

The zero field supplies no reliable opcode or direction. It does not show that no control procedure was outstanding. In the [separate Mac trial](S8-Controller-Trace.md), the Mac reported 0x22 at about 40 seconds. The S8 supervision timeout of 5 seconds fits the later loss. The [Bluetooth Link Layer specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/low-energy-controller/link-layer-specification.html) distinguishes the two timers. The iPhone side was not captured in these eight observations.

A synchronized over-the-air capture from before connection initiation through at least 50 seconds is needed to check the opening LL control exchanges and their directions. Confirm capture continuity before treating an absent response as proof. No ROM or firmware change is warranted by this event alone. Shell root was revoked and SELinux remained enforcing.
