# Galaxy S8 BLE timeout investigation

16 December 2026 · SM-G950F · LineageOS 23.2 build 1793040088 · Tether S8 Classic 20

## Evidence from the running phone

Kernel 4.4.302 g32aa592753dd has CONFIG_BT_BCM43XX and CONFIG_BCM4361 enabled. CONFIG_BT_HCIUART is unset. Android is running android.hardware.bluetooth@1.0-service and com.android.bluetooth. The presence of a kernel Bluetooth subsystem alone does not establish that its HCI protocol timers control this link.

The comparable [Lineage 23.2 BCM43xx source](https://github.com/acroreiser/android_kernel_samsung_universal8895/blob/lineage-23.2/drivers/bluetooth/bcm43xx.c) sets a 1 s low-power timer and holds wake locks for 0.5 or 1 s. The exact running commit was unavailable in the public repositories checked. Live UART power logs were inaccessible to the shell.

## HCI

Two overlapping Android btsnooz snapshots showed seven distinct complete connections. Each ended with HCI Disconnection Complete, status 0, reason 0x08. Durations in seconds were 45.096, 45.073, 45.099, 45.076, 45.082, 45.050 and 45.058. No HCI Disconnect command (0x0406) preceded these losses in the captured connections.

In a representative link the controller completed the LE remote features read at 64 ms and the remote version read at 68 ms. The PHY update completed at 91 ms (1M both directions). The parameter update completed at 2.401 s with interval 45 ms, latency 0 and supervision timeout 5 s. Disconnection arrived at 45.058 s. The timing fits a possible link layer procedure timeout on the peer followed by the S8 supervision timeout. The HCI log does not show the actual radio control PDUs and cannot identify the failed exchange or establish which device is at fault.

## Temporary test client

The client joined the existing Tether GATT link and verified the Tether service UUID before each request. The durations below use Android ACL timestamps or elapsed time from the client joining a fresh link. A reconnection counts as a failure.

| Trial | Observed outcome |
| --- | --- |
| Request MTU 517 on established link | No successful negotiation. Callback returned 23 and status 133 at loss. ACL lifetime 45.074 s. |
| High priority | Confirmed interval 11.25 ms, latency 0. Lost after 44.968 s from client connection. |
| Low power | Confirmed interval 120 ms, latency 2. Lost after 44.640 s from client connection. |
| MTU 517 request plus high priority | Interval 11.25 ms confirmed. MTU failed with status 133. Local termination 0x16 at 33.091 s, about 30 s after the MTU request. Distinct from the baseline timeout. |

Tether reconnected and received a matching receipt. The probe was removed and the full local bug report deleted. No change was made to the ROM, firmware or Tether.

## Conclusion

No tested parameter prevented the failure. A [40 s link-layer response timer](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/low-energy-controller/link-layer-specification.html) could account for the timing, but HCI alone does not prove that. The next discriminating measurement is a passive BLE over-the-air capture from before connection through loss, checking for a repeated or unanswered LL control procedure and its direction. A non-Apple peer also helps isolate interoperability. Avoid deploying the MTU probe as a workaround.
