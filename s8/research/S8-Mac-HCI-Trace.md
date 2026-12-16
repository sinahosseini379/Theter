# Direct Mac–SM-G950F Bluetooth trace after enabling Apple logging

16 December 2026, Tehran time. macOS 27.3. Apple PacketLogger 26.0.0. The Mac advertised the BLECheck service and Samsung acted as the BLE central. Tether remained running. The test read a static byte every eight seconds. Mac intervals are relative to the successful remote version event, not to the start of the radio connection. Android durations use Android's own clock.

| Mac controller handle | Version complete | Disconnection | Elapsed | Mac reason | Android ACL duration |
|---|---|---|---:|---|---:|
| 0x0057 | 14:42:34.877 | 14:43:14.881 | 40.004 s | 0x22 | 45.041 s |
| 0x0045 | 14:44:03.026 | 14:44:43.026 | 40.000 s | 0x22 | 45.050 s |

The Android controller reported 0x08 on both links. Re-running BLECheck interrupted an intermediate connection (0x005D, reason 0x13 at the Mac). The last connection started near the end of capture. Neither was counted as a natural loss.

## What completed

- HCI Read Remote Version Information and LE Read Remote Used Features succeeded in each run.
- The Mac received LE Remote Connection Parameter Request at +0.915 and +1.050 seconds. It issued reply 0x2020, with successful Command Complete at +0.919 and +1.053 seconds. This confirms acceptance by the Mac controller. It does not confirm delivery over the air. No LE Connection Update Complete appeared on those handles. The requests occurred too late to explain a 40-second timer starting near the version callback.
- Five ATT reads received responses on each link. The last responses came at +33.135 and +33.284 seconds. The Mac did not issue HCI Disconnect on either link.

## Interpretation

The HCI disconnection event reported LL Response Timeout on the Mac. The S8 detected supervision timeout roughly five seconds later. The version callback is a time reference, not evidence that the version request failed. The trace lacks the over-the-air LL control opcode. No individual controller procedure or faulty device can be identified conclusively. This run tested the Mac, not an iPhone HCI trace. A passive BLE trace starting before connection or a controller trace with LL control packets would distinguish the procedures.

[Bluetooth controller error 0x22](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-62/out/en/architecture%2C-change-history%2C-and-conventions/controller-error-codes.html) · [Link Layer procedure response timer](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/low-energy-controller/link-layer-specification.html)
