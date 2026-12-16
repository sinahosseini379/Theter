# Galaxy S8 BLE initial interval test

16 December 2026 · SM-G950F · LineageOS 23.2 · S8 central, iPhone peripheral

The Android Bluetooth service was cycled with both aggressive initial connection interval bounds temporarily set to 24 units (30 ms). UART records showed LE Create Connection bounds 24–24, latency 0 and supervision timeout 5 s. All three complete connections started at 30 ms and reported a successful update at 30 ms about four seconds later.

| Controller UART start (s) | Disconnect (s) | Duration (s) | HCI reason |
|---:|---:|---:|---|
| 52178.488448 | 52223.581871 | 45.093 | 0x08 |
| 52224.368820 | 52269.445264 | 45.076 | 0x08 |
| 52269.885465 | 52314.951378 | 45.066 | 0x08 |

A fourth link was closed locally during restoration and excluded. Both temporary properties were removed. The second power cycle restored bounds 8–16 and the next connection started at 15 units (18.75 ms). Shell root access was revoked.

Changing the initial interval to 30 ms did not prevent the timeout. The earlier Mac-side 40 s link layer timeout and the S8 supervision period are consistent with this timing. These host logs cannot identify an unanswered control packet or attribute the fault to the ROM. A synchronized over-the-air capture from before connection establishment would help distinguish the procedures involved.

[Related HCI investigation](S8-BLE-HCI.md) · [LineageOS connection parameters](https://github.com/LineageOS/android_packages_modules_Bluetooth/blob/lineage-23.2/system/common/le_conn_params.cc)
