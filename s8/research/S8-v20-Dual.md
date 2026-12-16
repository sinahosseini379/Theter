# Tether S8 v20 Dual · Locked iPhone recovery

Tested on 16 December 2026 in Tehran with a Galaxy S8 and iPhone 16 Pro. See S8-Dual-Gap.md for the earlier baseline. S8-v20-Dual.patch is incremental from the Recovery build. Both apps were updated in place. The free-team iOS build includes PhoneWidget and omits the default calling entitlement.

## Changes

Android retains the last authenticated Bluetooth peer in memory across adapter shutdown and resets direct retry timing. A normal stop discards that state. iOS listens for the Tether service after losing the verified subscription or beginning network recovery. An advertisement can prompt a session check. It grants no trust. Normal authentication remains required.

## Device results

- Android update alone at 20:49 failed. Direct attempts expired and the locked phone had no test SMS before reopening.
- With both updates, Wi-Fi and Bluetooth were switched off. No Tether clients were present when the unread local SMS and simulated incoming call were created. Restoration began around 20:55:58. The iPhone verified a reverse BLE wake at 20:56:01.584, authenticated UDP at 20:56:08.106 and recorded ringing at 20:56:08.136. The matching SMS was unread. The owner saw both on the lock screen. Device clocks may differ. The first recovery advertisement preceded restoration, so the test does not establish which code change was decisive.
- With no synthetic events, Wi-Fi was enabled four seconds before Bluetooth. BLE recovered at 20:57:14. Wi-Fi remained unassociated until a manual Android Wi-Fi scan was requested. The iPhone stayed locked, received a recovery advertisement at 20:58:36.984 and authenticated UDP at 20:58:37.538. This trial required help restoring the underlying network.

Both radios are on. Shell WRITE_SMS returned to ignore. Test rows were removed and local copies discarded. No carrier call or SMS was sent. The periodic controller disconnect, address rotation, force quit, process death and missed-call history remain outside the demonstrated result.
