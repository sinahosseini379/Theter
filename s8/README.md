# S8 build and test guide

Use the repository as checked out. The cumulative patches described in the historical notes are already applied. The Android app ID is `app.tether.android.s8`. The builds are experimental. Keep signing files, local config and pairing data private.

## Phone v41

[Phone v41 APK and iOS packages](https://github.com/sinahosseini379/Theter/releases/tag/s8-v41) · [Optional modules](https://github.com/sinahosseini379/Theter/releases/tag/s8-v27) · [Research index](research/README.md) · [Receiver](receiver-trial/README.md) · [Bluetooth](aqdg-persistent/README.md)

Install v41 on both devices. See [direct Bluetooth tests](research/S8-v41-Direct.md). Keep the widget extension when signing. Re-signing with a different identity can require pairing again. The default calling and messaging capabilities require a compatible provisioning profile. For status without Dynamic Island select the silent notification in Link. It can be dismissed.

Install the two optional ZIPs separately through KernelSU on the tested device only. Reboot with no call underway. Verify the HCI revision and test a non-sensitive call before relying on the setup. Firmware authenticity has not been independently verified. The older patch is device-specific and may cause Bluetooth instability. Disable the relevant module and reboot to roll back.

To rebuild both modules use Bash, Go, zip and shasum from the repository root. Extract the exact patch.hcd from Phone-S8-AQDG-2.0.zip, then run `bash s8/build-modules.sh /path/to/patch.hcd`. The script checks the firmware digest and writes separate rebuilt archives under outputs. The binary firmware is a third-party component outside the project source license.

## Android

Use JDK 17, Android SDK 36 and the [upstream build prerequisites](../docs/BUILD.md). From the repository root run

```sh
cd android
./gradlew :app:assembleRelease :app:testDebugUnitTest :helper:testDebugUnitTest
python3 ../s8/verify-classic.py app/build/outputs/apk/release/app-release.apk --reverse-wake
```

The app falls back to local debug signing unless a release key is configured. A different signing certificate cannot update a previously installed APK. The v14 app test run passed 495 tests. These tests do not measure carrier call quality.

## iOS

For development open ../ios/Tether.xcodeproj and configure your own signing team and unique bundle ID using ios/Config/Local.xcconfig.example. The Xcode project uses Perception. The unsigned IPA uses a separate iOS 17+ SwiftUI Observation adaptation in a temporary build directory. Use a clean checkout on a Mac with Xcode 27.2 and Python 3.

```sh
cd s8
bash ios7.sh
python3 package13.py
```

## Android v28

See the [24-hour v27 baseline and v28 recovery measurements](research/S8-v28-Recovery.md). After a timeout on a verified session, actively scan for up to two seconds, then try the verified address. A stale scan callback cannot interrupt a newer scan. A six-second direct connection deadline is separate from the setup deadline. On the tested build 516 app and 99 helper unit tests passed.

## Phone v23

The Android package and iOS application identifiers stay unchanged. Use outputs/Phone-v23-resign.ipa as the input for re-signing. Its ad hoc signature declares com.apple.developer.calling-app and com.apple.developer.messaging-app. The signing service must provision both and retain them in the signed app. Sign PlugIns/PhoneWidget.appex separately. No dylib injection is required. The unsigned build is Phone-v23-unsigned.ipa. For a personal Xcode team set TETHER_CALLING_PROFILE=Config/Personal.entitlements. That build lacks the two default app capabilities.

Use iOS 18.2 or newer to check Settings → Apps → Default Apps. Open a tel link and an im link on cold and warm launches. Confirm that no call or SMS is sent until the user acts. The SIM remains on the Android phone. In Contacts choose iPhone, grant limited or full access, then create and edit a test contact. Verify that the name changes in Phone and no Android contact was added. The Samsung segment retains manual imports.

The lock screen status defaults to a silent notification. The OS controls presentation, and dismissing the notice clears it until the next status change or manual refresh. The former Live Activity remains optional.

On a shared LAN, the authenticated s8.offer advertises repair. Type 4 contains a big-endian two-byte previous frame length, that frame and the current frame. Both include codec and sequence. Android uses the previous packet only to fill a single missing sequence. Type 3 stays compatible with older peers. Verify voice with a consenting listener using the iPhone earpiece, with and without Wi-Fi jitter. Check the call report for gaps and underruns. The minimum uplink buffer target is 30 ms to absorb short bursts.

## Android v20 and iPhone build 1030921 with BLE receipts

The iPhone now publishes a notify characteristic for receipts. When the channel supports receipts Android subscribes after verifying the peer. The iPhone echoes the 12-byte nonce only after authenticating the whole route packet. This receipt is a delivery hint, never permission to trust a peer. Android coalesces pending wake requests, waits for both write completion and the matching receipt, and sends a fresh snapshot after a dropped connection. It keeps compatibility with the earlier write-only channel. This queue is in memory, and does not store call or message content.

On SM-G950F running LineageOS 23.2 and iPhone 16 Pro, radio disconnections are still reproducible at approximately 40–45 seconds. Check actual controller disconnections separately from app recovery. Run the internal wake command near second 42 and look for `resuming queued wake` and `receipt matched` after reconnection. These confirm a wake was processed, not that the radio connection was uninterrupted.

## Android v19 and iPhone build 1030921

On Android 12+ allow Nearby Devices for the filtered BLE scan. Open the paired iPhone app in the foreground for initial discovery. Android reads a pairing proof and delivers each encrypted 40-byte route in two 20-byte writes. The iPhone validates the full frame before using any address or checking the TCP session. If the reverse link has not delivered a frame after 100 seconds the iPhone can also try the legacy central role. A changed Bluetooth address or restarted phone may require foreground discovery again. Keep both apps running and Bluetooth enabled.

Lock the iPhone and use the local Android test hook to send a wake without placing a call.

```sh
adb shell am broadcast -n app.tether.android.s8/app.tether.link.DebugReceiver -a app.tether.DEBUG --es cmd wake
```

Look for a new `BLE: reverse wake verified` in the iPhone link log and `Reverse: wake acknowledged 0` on Android. A TCP connection alone does not confirm BLE delivery.

## v18 iPhone with v17 Android

Check Link for the last CallKit action. Verify incoming, answering, hanging up, and outgoing with an agreed test call. With compact mode enabled the in-app full-screen controls open only from the return banner. Verify a tel link presents a confirmation when the app is selected under Default Apps → Calling. The setting is controlled by iOS. See [Apple’s requirements](https://developer.apple.com/documentation/callkit/preparing-your-app-to-be-the-default-calling-app).

## v17 device checks

1. Install both v17 builds with the existing signing identities. Enable Local Network, Bluetooth and Live Activities on iPhone. Pair once if needed.
2. With shared Wi-Fi enabled, move both phones from one trusted LAN to another, then connect the iPhone to the S8 hotspot and back again. Check for an authenticated session after each switch without scanning. BLE carries encrypted address lists. On shared Wi-Fi, Bonjour also carries them on Android 13+. The TCP handshake still checks the peer. On a hotspot, the iPhone also sends an authenticated UDP query to the private Wi-Fi gateway on port 41783. Check the Link log for a verified route. Keep both phones in Bluetooth range for background events.
3. Lock the iPhone and test a call and a text after several minutes. Verify the Galaxy S8 battery percentage and both slot levels against Link. Check that unknown slots use a dash, stale data is marked after five minutes, and toggling the display off removes the activity. iOS controls wake delivery and activity duration. Force-quitting prevents background delivery until relaunch.
4. Disable shared Wi-Fi on Android. Check that the LAN listener and Bonjour advertisement disappear and the hotspot still works.

5. Check Link for BLE subscription and Background App Refresh scheduling. A scheduled request is distinct from a completed refresh. Check for the last refresh result after iOS grants execution time.
6. Verify normal notification mode with lock screen notifications allowed. Toggle it off and check the Live Activity status or the missing extension diagnostic.

## Synthetic checks

From s8 on macOS, run each script with Bash.

- `bash sim13/run.sh` and `bash irregular/run.sh` compare v10 and v13 with synthetic audio. The result columns are gap in ms, burst mode, mean depth in ms, concealment in ms, underruns and ms removed at the backlog ceiling.
- `swiftc ../ios/TetherCore/Sources/TetherCore/{Lock,Playout}.swift validate13/main.swift -o validate13/sim && validate13/sim` checks output across sample rates.
- `bash test9/run.sh` uses the compiled Android release classes, Gradle cache and Swift on macOS. It allows loopback only in generated test copies. It checks pairing, encrypted control, reconnect, UDP echo and fallback. Run in an isolated development environment. The temporary QR is local test data.

## Device checks

Receiver silencing was observed on the S8. The virtual headphone route affects system audio and may conflict with a real wired headset. Avoid inserting one during testing. The second Samsung audio switch is opt-in. A separate test tone reached the far party. Confirm voice and microphone isolation with a consenting test partner before relying on this path. See [v14 notes](history/README-v14.md) for rollback details.
