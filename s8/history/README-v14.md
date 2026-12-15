# Tether S8 Classic V14
Unofficial experiment based on amirwmr/tether v1.3.8. Includes an iOS project and a cumulative patch. The APK upgrades V12. Sign the unsigned IPA with your sideloading tool or build in Xcode. Existing Android app permissions, including Bluetooth setup for its legacy service, still apply.

## Connect
1. Restart the updated S8 helper. Prefer the Wi-Fi hotspot. Enable Bluetooth tethering, then tap the S8 in iPhone Bluetooth settings. Alternatively enable the S8 hotspot and join it on the iPhone. Use one route initially. Mobile data charges can apply.
2. Open Android pairing. Wait for V9 TCP and the private address below the default QR. If absent, check tethering and reopen the Android service. Do not select the legacy QR. The code is sensitive and expires.
3. Use the iPhone Link screen scanner and grant Local Network. Scan again if the Android IP changes. A different phone replaces synced iPhone data. Confirm session up over tcp, then authenticated UDP ready. Verify UDP audio arriving during an ordinary non-sensitive test call. Keep the iPhone app in the foreground. The Android phone may still supply the microphone. Do not rely on this build for emergency calls or delivery in the background.

## Design and limits
V13 iOS uses private IPv4 endpoints in the QR, with no CoreBluetooth setup for the link. Android retains its legacy Bluetooth peripheral for older clients. TCP port 41783 is bound on recognized downstream interfaces such as bt-pan and swlan0. The listener limits clients by IPv4 subnet and socket count. Android's service must be active. A Wi-Fi hotspot address precedes PAN if both are listed. Stored addresses come from the authenticated setup. There is no network-wide discovery. An unavailable route is retried and the next QR address tried. iOS can suspend networking when inactive, so incoming calls and messages may be delayed or missed.

Pairing, call control and sync use Tether's existing P-256 handshake and sealed records over TCP. UDP uses a fresh per-session key sent inside that channel and the same interface as TCP. After heartbeat expiry audio can fall back to the sealed TCP stream. No carrier microphone injection changes. Browser and Bluetooth-specific hints from the upstream app may remain.

## Build
Open ios/Tether.xcodeproj and choose your signing team and unique bundle ID in ios/Config/Local.xcconfig per the example. This project retains upstream Perception. The distributed IPA instead uses SwiftUI and Observation adaptations for iOS 17+ with Swift compiler and actool. For that route place ios under work/tether and native.py, ios7.sh and package13.py under work. Run bash ios7.sh then python3 package13.py from work on macOS with Xcode 27.2.

For Android apply S8-Classic-v14.patch once with git apply to a clean v1.3.8 checkout, then run ./gradlew :app:assembleRelease :app:testDebugUnitTest in android with SDK 36 and JDK 17. The patch also includes iOS changes, already present in the included Xcode project. Signing keys are not distributed. See LICENSE and NOTICE.

## Validation
495 Android app tests passed including subnet checks and TCP stream/close. Loopback test uses Swift client logic with test-only localhost allowed and a Java harness with the Android Kotlin handshake and VoiceBox classes. Pair, encrypted controls, reconnect, encrypted UDP audio frame echo and TCP audio fallback passed using synthetic payloads. Test sources included for reference, with local build path assumptions in run.sh. No physical phone, carrier, background, or sound-quality test was performed.

## V10 changes
Wi-Fi UDP traffic requests expedited forwarding and the iOS heartbeat runs every 30 ms during calls. The burst buffer starts at 80 ms with a 180 ms adaptive target limit and a 400–430 ms emergency ceiling. Extra buffering can increase latency. sim10/main.swift uses 60 seconds of synthetic audio and a recurring burst every two seconds.
## V12 Android only
Use with the V13 iOS client. On SM-G950F SDK 36 only, the shell helper requests a wired headphone output during an active bridged, downlink-only call. This is system-wide routing and can divert other sounds. The app leaves the volume indices alone. If a headset is already detected or speakerphone is on it skips the virtual route. Avoid inserting headphones during the test since a real 3.5 mm headphone can share the same device identity. Audio will still play locally if routing fails. The S8 microphone remains live. No new microphone injection, network or iOS changes.
The helper releases the route on stop or session cleanup. After a crash the next helper startup checks a same-boot marker to clean up. If the headphone icon persists after hangup, disconnect any real headset and restart the phone. Test with a non-sensitive call. The manual route was tested on a real device separately from the automated call logic. Some labels retain older version numbers.

## V14 Android experimental microphone
Use with iOS V13. For SM-G950F on SDK 36 only, Settings > iPhone microphone (S8) enables the experimental second Samsung audio switch for the next bridged call. The default is off. Leave the S8 physically separate from the iPhone for a non-sensitive test call. Both microphones may be active. A tone reached the far party in an independent manual test. That does not verify actual microphone quality, echo or microphone isolation. The second switch is attempted only with a virtual headphone owned by the helper, an active call, voice_downlink capture, and both switches initially off. No SIM diversion setting is touched. If the route changes or voice fails, end the call and turn the option off. Restart the S8 if audio does not return. Do not use for critical calls. The code includes no signing keys.
