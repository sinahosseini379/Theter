# Tether S8 Classic v6 — experimental
Built from amirwmr/tether v1.3.8. This is an unofficial build. Update the v5 APK. Force-stop the original Android app and quit the original iPhone client. Sign the IPA with your sideload tool or use the Xcode project. No Apple credentials or profiles are included.

## Test
Start the Android audio helper. Before opening Tether, enable Bluetooth tethering and connect manually as before. If using a Wi-Fi hotspot on the S8, enable that first too and join it on the iPhone. Open the new apps, pair with a new QR if necessary, grant Local Network access. Wait for S8 v6: authenticated UDP ready in both logs. A new call should show S8 v6: UDP Opus 32000 on Android. Try a non-sensitive call. Android may still use its own microphone. No change to microphone injection or Android call permissions.

## Transport
Only GATT sessions request the additional route. An encrypted control record carries a fresh random AES-256-GCM key and one private IPv4 endpoint. Both directions use separate nonce prefixes and monotonic per-session counters. The S8 picks one interface at setup, preferring hotspot then Bluetooth PAN then regular Wi-Fi. If networks change, reconnect the apps. Peer heartbeats are sent while linked. After 3.5 seconds without confirmation the affected sender falls back to Bluetooth. Codec rate is chosen when audio starts. A lost Bluetooth control session still interrupts calls. Mobile data charges are possible when using tethering. No on-device or background testing has been done.

## Xcode
Open ios/Tether.xcodeproj with Xcode and select Tether. Set your team and a unique bundle ID in ios/Config/Local.xcconfig using the example, or use Signing & Capabilities. Let Xcode resolve Swift packages, select the iPhone and Run. This project retains the upstream Perception UI dependency. The supplied unsigned arm64 IPA uses the same TetherCore with iOS 17+ native Observation UI adaptations, generated with native.py for the direct compiler build. The UI build uses SwiftUI.State via a type alias and Group as the view wrapper. The included iosbuild.sh expects the tree under work/tether/ios and native.py under work. Run on a clean build directory. Package assets and Info.plist with package.py after the build. No provisioning is included.

## Android
Apply S8-Classic-v6.patch to a clean v1.3.8 checkout with git apply, then run ./gradlew :app:assembleRelease :app:testDebugUnitTest in android (JDK 17, SDK 36). Patch includes iOS changes as well. Different Android signing keys cannot update the supplied APK. See LICENSE and NOTICE.
