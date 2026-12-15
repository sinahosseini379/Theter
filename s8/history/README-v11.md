# Tether S8 Classic V11
Unofficial experiment based on amirwmr/tether v1.3.8. Includes an iOS project and a cumulative patch. The APK upgrades V10. Sign the unsigned IPA with your sideloading tool or build in Xcode. Existing Android app permissions, including Bluetooth setup for its legacy service, still apply.

## Connect
1. Restart the updated S8 helper. Prefer the Wi-Fi hotspot. Enable Bluetooth tethering, then tap the S8 in iPhone Bluetooth settings. Alternatively enable the S8 hotspot and join it on the iPhone. Use one route initially. Mobile data charges can apply.
2. Open Android pairing. Wait for V9 TCP and the private address below the default QR. If absent, check tethering and reopen the Android service. Do not select the legacy QR. The code is sensitive and expires.
3. Use the iPhone Link screen scanner and grant Local Network. Scan again if the Android IP changes. A different phone replaces synced iPhone data. Confirm session up over tcp, then authenticated UDP ready. Verify UDP audio arriving during an ordinary non-sensitive test call. Keep the iPhone app in the foreground. The Android phone may still supply the microphone. Do not rely on this build for emergency calls or delivery in the background.

## Design and limits
V10 iOS uses private IPv4 endpoints in the QR, with no CoreBluetooth setup for the link. Android retains its legacy Bluetooth peripheral for older clients. TCP port 41783 is bound on recognized downstream interfaces such as bt-pan and swlan0. The listener limits clients by IPv4 subnet and socket count. Android's service must be active. A Wi-Fi hotspot address precedes PAN if both are listed. Stored addresses come from the authenticated setup. There is no network-wide discovery. An unavailable route is retried and the next QR address tried. iOS can suspend networking when inactive, so incoming calls and messages may be delayed or missed.

Pairing, call control and sync use Tether's existing P-256 handshake and sealed records over TCP. UDP uses a fresh per-session key sent inside that channel and the same interface as TCP. After heartbeat expiry audio can fall back to the sealed TCP stream. No carrier microphone injection changes. Browser and Bluetooth-specific hints from the upstream app may remain.

## Build
Open ios/Tether.xcodeproj and choose your signing team and unique bundle ID in ios/Config/Local.xcconfig per the example. This project retains upstream Perception. The distributed IPA instead uses SwiftUI and Observation adaptations for iOS 17+ with Swift compiler and actool. For that route place ios under work/tether and native.py, ios7.sh and package10.py under work. Run bash ios7.sh then python3 package10.py from work on macOS with Xcode 27.2.

For Android apply S8-Classic-v11.patch once with git apply to a clean v1.3.8 checkout, then run ./gradlew :app:assembleRelease :app:testDebugUnitTest in android with SDK 36 and JDK 17. The patch also includes iOS changes, already present in the included Xcode project. Signing keys are not distributed. See LICENSE and NOTICE.

## Validation
489 Android app tests passed including subnet checks and TCP stream/close. Loopback test uses Swift client logic with test-only localhost allowed and a Java harness with the Android Kotlin handshake and VoiceBox classes. Pair, encrypted controls, reconnect, encrypted UDP audio frame echo and TCP audio fallback passed using synthetic payloads. Test sources included for reference, with local build path assumptions in run.sh. No physical phone, carrier, background, or sound-quality test was performed.

## V10 changes
Wi-Fi UDP traffic requests expedited forwarding and the iOS heartbeat runs every 30 ms during calls. The burst buffer starts at 80 ms with a 180 ms adaptive target limit and a 400–430 ms emergency ceiling. Extra buffering can increase latency. sim10/main.swift uses 60 seconds of synthetic audio and a recurring burst every two seconds.
On the SM-G950F without a headset, when capture opens and injection fails, the updated helper retries the receiver key after routing and requests a voice stream mute. It attempts to restore its mute on stop. Check the S8 receiver log and both sides of an ordinary call. A true flag cannot confirm physical silence. If audio is lost, end the call and revert to V9 from source if needed. The S8 mic remains active if injection fails. Some UI labels retain V9.

## V11 Android only
Use the V10 iOS client. The SM-G950F helper checks the receiver stream every 200 ms during a bridged, downlink-only call. If Telecom raises the volume when the call connects, the helper requests mute again. Manually raising the receiver volume can be overridden while bridged. Switching away from receiver releases the stream mute acquired by this helper. Test with a non-sensitive call, confirm audio on iPhone, check the S8 physically and confirm normal audio after hangup. No change to network timing, injection or microphone behavior. The microphone on the S8 may remain live.
