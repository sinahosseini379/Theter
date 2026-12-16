# Locked iPhone delivery during BLE recovery

16 December 2026, Tehran time. Galaxy S8 running 1.3.8-s8classic.20-recovery. The iPhone was locked. Local test inputs used Android's test line and inbox. No carrier call or SMS was placed.

| Test | S8 BLE disconnect | Input on S8 | iPhone BLE wake verified | Observed outcome |
|---|---|---|---|---|
| Incoming SMS marked read | 16:04:19.483 | 16:04:19.845 | 16:04:22.389 | Saved in iOS. No alert, expected for a read item. |
| Incoming test call | 16:05:04.865 | 16:05:05.156–05.315 | 16:05:08.212 | iOS logged ringing at 16:05:05.322. User confirmed lock-screen ring. Test call ended after 18 s. |
| Incoming unread SMS | 16:08:06.660 | 16:08:07.011–08.508 | 16:08:09.536 | Saved as unread in iOS. User confirmed lock-screen notification. |

Times are local to each device. BLE recovery includes GATT setup and authentication. The network path was available. The call reached iOS before BLE wake verification. SMS receipt was checked by matching the test ID and marker in the iPhone app store. Exact notification time was not measured. This does not isolate delayed replay or test simultaneous network failure.

The SMS app-op for shell was returned to ignore and both synthetic inbox rows were removed from Android. Temporary local device data copies were removed.
