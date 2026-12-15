# S8 build and test guide

Use the repository as checked out. The cumulative patches described in the historical notes are already applied. The Android app ID is `app.tether.android.s8`. The builds are experimental. Keep signing files, local config and pairing data private.

## Android

Use JDK 17, Android SDK 36 and the [upstream build prerequisites](../docs/BUILD.md). From the repository root run

```sh
cd android
./gradlew :app:assembleRelease :app:testDebugUnitTest
python3 ../s8/verify-classic.py app/build/outputs/apk/release/app-release.apk
```

The app falls back to local debug signing unless a release key is configured. A different signing certificate cannot update a previously installed APK. The v14 app test run passed 495 tests. These tests do not measure carrier call quality.

## iOS

For development open ../ios/Tether.xcodeproj and configure your own signing team and unique bundle ID using ios/Config/Local.xcconfig.example. The Xcode project uses Perception. The unsigned IPA uses a separate iOS 17+ SwiftUI Observation adaptation in a temporary build directory. Use a clean checkout on a Mac with Xcode 27.2 and Python 3.

```sh
cd s8
bash ios7.sh
python3 package13.py
```

The output is ../outputs/Tether-S8-v13-unsigned.ipa. Sign it yourself before installation. The name ios7.sh is historical.

## Synthetic checks

From s8 on macOS, run each script with Bash.

- `bash sim13/run.sh` and `bash irregular/run.sh` compare v10 and v13 with synthetic audio. The result columns are gap in ms, burst mode, mean depth in ms, concealment in ms, underruns and ms removed at the backlog ceiling.
- `swiftc ../ios/TetherCore/Sources/TetherCore/{Lock,Playout}.swift validate13/main.swift -o validate13/sim && validate13/sim` checks output across sample rates.
- `bash test9/run.sh` uses the compiled Android release classes, Gradle cache and Swift on macOS. It allows loopback only in generated test copies. It checks pairing, encrypted control, reconnect, UDP echo and fallback. Run in an isolated development environment. The temporary QR is local test data.

## Device checks

Receiver silencing was observed on the S8. The virtual headphone route affects system audio and may conflict with a real wired headset. Avoid inserting one during testing. The second Samsung audio switch is opt-in. A separate test tone reached the far party. Confirm voice and microphone isolation with a consenting test partner before relying on this path. See [v14 notes](history/README-v14.md) for rollback details.
