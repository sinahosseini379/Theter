# Tether S8 Classic, experiment 4

Unofficial Android SIM-phone update for Tether S8. Package app.tether.android.s8. Local test signature, version code 1030902. Based on amirwmr/tether v1.3.8 at e0a79c1d222fd45b3e3e0d306cc7b4b80487f3e6.

The Android app no longer initiates an LE GATT client to hold or pulse connections. It no longer requests 2M or connection priority. Incoming BLE, advertising, L2CAP, GATT, the encryption protocol, codecs and stale transport handling remain. The OS or peer can still initiate LE. The Link Log labels are inferred from observed ACL events and do not guarantee the active transport.

## Test

Update the previous S8 test build. Force stop the separate official version if installed. Turn on Bluetooth tethering on the S8 and connect the iPhone manually before opening the iOS app. Use an existing pairing or pair in Tether with a fresh QR code. Check for a session lasting at least two minutes, two-way speech and reconnection after a screen lock. A system Bluetooth connection alone does not prove a Tether session. Background reconnects can be slower.

## Rebuild from the original release

Use JDK 17, Android platform 36 and build tools 36.0.0. See docs/BUILD.md and NOTICE for dependency and licensing details. In the extracted directory run

```sh
git clone --depth 1 --branch v1.3.8 https://github.com/amirwmr/tether.git
git -C tether apply ../S8-Classic-v4.patch
(cd tether/android && ./gradlew :app:assembleRelease :app:testDebugUnitTest)
python3 verify-classic.py tether/android/app/build/outputs/apk/release/app-release.apk
```

New builds signed with a different local key cannot update the provided APK. The verification script checks compiled Android Bluetooth API references, not radio behavior.

## Inherited from experiment 3

On GATT, PONG is queued in the urgent lane with call events, so the next sync page cannot jump ahead of it. The sender still finishes any record in progress before processing the next item. Bulk GATT sync uses a page weight of 750, at most 182 bytes per notification within the negotiated MTU, 4 ms between pieces and a pause of at least 30 ms before the next bulk record. The first large sync can take longer. This pacing does not apply to audio. Record authentication, call codecs and the iPhone app are unchanged.

Android Link Log reports the GATT MTU and per-session notification statistics on closure. The sent count includes congestion callbacks and does not establish delivery to the iPhone. Missing callbacks, congestion and queue sizes are clues, not proof of the cause of an authentication error. This is an experimental mitigation, not a verified radio fix.

## Changes in experiment 4

On GATT the TX characteristic now uses indications only. The wake characteristic remains notification-only. Confirmations are required per TX fragment, including control and audio. A missing confirmation ends the affected stream instead of continuing with a possible gap. No retransmission or authentication bypass is attempted. New bulk sync records wait until 350 ms after the most recent audio frame. This may delay sync and queued normal messages. A record already being written must finish before a higher-priority record can start.

Check Android Link Log for "S8 v4: TX indications enabled". A "TX notify-only request" can mean stale service metadata. No iOS binary is included. Throughput, iPhone compatibility, and audio quality require a physical test. The microphone injection path on the Android phone is unchanged. Test an idle session first. Verify the active mic before discussing private information.
