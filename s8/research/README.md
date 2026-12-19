# Galaxy S8 field tests • 15–19 December 2026

Times use Tehran local time. The notes below capture individual experiments, including failures. Hardware was an Exynos Galaxy S8 SM-G950F with LineageOS 23.2 build 1793040088 and a Semco E32 controller. Results do not establish compatibility with other builds or phones.

[Phone v41 direct Bluetooth measurements and monitoring](S8-v41-Direct.md) · [v28 recovery](S8-v28-Recovery.md)

## What changed

| Stage | Observed result |
|---|---|
| v16–18 | Authenticated discovery, background wake, CallKit and status display. Installation with Xcode preserved the widget and the user confirmed a complete lock-screen card. A different signing identity required pairing again. No successful default calling or messaging entitlement was demonstrated. |
| v19–20 | Android initiates a reverse GATT connection. The iPhone acknowledges authenticated events. Pending events can be retried. See the gap tests below for delayed delivery and failures. |
| Phone v23–25 | Local iPhone contacts, silent status notification and audio buffering changes. A real carrier call stalled. After reboot the stock dialer worked, and v25 relayed voice both ways with sound still audible on the Samsung receiver. |
| v26 | Stream mute stopped local audio after answer, but the far end lost the iPhone voice. Packet counts alone missed the failure. Do not deploy v26. |
| v27 | Removed stream mute on the supported S8. Phone refreshes a short-lived lease during bridging. The separate receiver service saves both HPOUT3 Digital Switch values and gates that output during dialing and active bridging. Outgoing calls with the temporary gate and a real incoming call after a reboot with the installed module had clear two-way speech and no audible Samsung earpiece output, as reported by the tester. Both normal release and lease expiry restored [1, 1] in mixer checks. Android returned to MODE_NORMAL with volume 8/15. This does not prove Samsung microphone isolation. |

## Bluetooth and recovery

The original controller revision 0x195 and Oreo 0x147 exhibited roughly 45-second drops. AQDG 0xd2 held for 421 seconds in an early run. Controller diagnostics did not identify a specific unanswered link-layer request. A previous time-limited module was interrupted on shutdown and disabled itself before 24 hours. There was also a Bluetooth timeout during the earlier audio investigation. Causality is unresolved.

The new 2.0 overlay loaded automatically after reboot on December 17 before first unlock. With the Link screen open the same GATT session was observed from 00:37:11.889 to 00:40:52, with matching acknowledgements and no observed reconnect. The locked iPhone subsequently acknowledged test events. The [completed v27 observation and v28 recovery tests](S8-v28-Recovery.md) recorded one disconnect in 24 hours on v27. The v28 controlled tests recorded a receipt after 2.831 seconds with Link visible and 4.979 seconds with the iPhone locked. The two versions were tested under different conditions.

The [monitor](monitor-24h.sh) runs under Android shell in a fresh private directory. It filters Reverse events and samples GATT state approximately every two minutes. Compare opening times, process changes, state transitions and matched receipts. A quiet interval alone does not prove a disconnect. Reboot, process death or sleep may interrupt coverage. No personal message databases, raw captures, device identifiers or signing keys are needed.

## Evidence by experiment

- [S8-AQDG-comparison](S8-AQDG-comparison.json)
- [Galaxy S8 Semco firmware trial](S8-AQDG-trial.md)
- [Tether S8 – AQDG 24h](S8-AQDG24.md)
- [Galaxy S8 call audio investigation](S8-Audio-v25.md)
- [Galaxy S8 BLE timeout investigation](S8-BLE-HCI.md)
- [Galaxy S8 BLE initial interval test](S8-BLE-Initial-Interval.md)
- [SM-G950F BLE disconnection report](S8-BLE-report.md)
- [S8-Bluetooth-comparison](S8-Bluetooth-comparison.json)
- [S8-Bluetooth-live-comparison](S8-Bluetooth-live-comparison.json)
- [SM-G950F controller diagnostics · 16 December 2026](S8-Broadcom-Debug.md)
- [Galaxy S8 controller trace investigation](S8-Controller-Trace.md)
- [DBFW+ Link Loss trial on BLE](S8-DBFW-BLE-Trial.md)
- [DBFW+ on the Galaxy S8](S8-DBFW-Plus.md)
- [Samsung S8 DBFW+ capability check and recovery experiment](S8-DBFW-Prerequisites.md)
- [Tether S8 v20 Recovery · Simultaneous link loss](S8-Dual-Gap.md)
- [Samsung S8 event 0x76 investigation](S8-Event76.md)
- [Locked iPhone delivery during BLE recovery](S8-Gap-Delivery.md)
- [S8-KernelSU-check](S8-KernelSU-check.json)
- [Direct Mac–SM-G950F Bluetooth trace after enabling Apple logging](S8-Mac-HCI-Trace.md)
- [Direct Mac to Galaxy S8 BLE check](S8-Mac-PacketLogger.md)
- [Galaxy S8 firmware comparison](S8-Oreo-AQDG-retest.md)
- [Galaxy S8 Bluetooth UART and RSSI test](S8-UART-RSSI.md)
- [Tether S8 v20 Dual · Locked iPhone recovery](S8-v20-Dual.md)

The [independent BLECheck source](../ble-check) reproduces the baseline without Phone. The v27 release archive includes historical patches and binaries for comparison only.
