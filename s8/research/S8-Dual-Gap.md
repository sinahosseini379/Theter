# Tether S8 v20 Recovery · Simultaneous link loss

16 December 2026, Tehran. Both trials used local synthetic input. Samsung Wi-Fi was disabled and Bluetooth was switched off. Android retained BLE_ON for scanning. Tether showed link_up false and an empty clients list before and during the test input. The iPhone journal showed no BLE wake during either outage. These observations establish application disconnection, not complete radio silence.

## Locked iPhone

An unread inbox row was created at 16:11:34.248. The simulated incoming line started around 16:11:38. Wi-Fi and Bluetooth restoration started at 16:11:41.490. Tether was still disconnected at 16:12:07 when the test call ended. The iPhone had no matching SMS before reopening. After opening Link, UDP authenticated at 16:12:49.096 and BLE wake was verified at 16:12:51.797. A local marker check confirmed the SMS was stored as unread. There was no ringing event for the ended call. Carrier missed-call history was not tested.

## Foreground iPhone

A separate simulated line was ringing with both links down at 16:13:30.312. Radio restoration began at 16:13:30.599. iPhone logged BLE wake at 16:13:34.129, incoming ringing at 16:13:35.711 and ended at 16:13:52.378. Device clocks were not synchronized for precise latency measurement.

Both radios were restored. Shell WRITE_SMS returned to ignore. The test SMS was deleted and its absence confirmed on both phones. Temporary local app data copies were removed.
