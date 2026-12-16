# SM-G950F BLE disconnection report

Tested on 16 December 2026, Tehran local time. The Android test has no network permission and uses the Nearby Devices permission group. It connects only to the test service and checks a one-byte value. The included APK is the exact Android test build. No device addresses, credentials, messages, signing keys or raw system logs are included.

## Finding

Both a Mac and an iPhone reproduced the timed disconnect with the same Galaxy S8. Android also reproduced it with Tether stopped, using an independent GATT client and a static, read-only Mac characteristic. This isolates the failure to interoperability involving the S8 under its current software stack. It does not distinguish a ROM issue from controller firmware, driver or hardware behavior. Both peers are Apple devices. No other ROM has been flashed.

## Environment

- SM-G950F dreamlte, universal8895, hardware revision 10, bootloader G950FXXU9DTF1
- LineageOS 23.2-20261026-UNOFFICIAL-dreamlte_gms, Android 16, BP4A.251205.006, kernel 4.4.302 build g32aa592753dd
- Bluetooth HCI HAL 1.0, manufacturer 15, HCI/LMP 5.0, HCI revision 0x0195, LMP subversion 0x411a
- bt_hwcfg identified BCM4347B0, target BCM4361B0, module semco_sem_r02j_e32_b0. Selected /vendor/firmware/bcm4361B0_semco.hcd, OnFirmwareConfigured result 0. The log also reports missing /etc/bluetooth/bt_vendor.conf. Whether that optional path matters is unknown.
- Mac BCM_4388, macOS 27.3. iPhone 16 Pro.

## Observations

| Test | Observation |
|---|---|
| Mac central to iPhone peripheral, Tether GATT subscription | Connected at t+4.72 s and still connected at t+185.01 s, when observation ended |
| Mac central to S8 peripheral | Mac stayed in connecting state. S8 logged radio links followed by 0x08 after about 40.8 s |
| S8 central to iPhone peripheral | Multiple successful writes and receipts. Repeated Android 0x08 around 45 s |
| Independent S8 to Mac, Tether stopped | First dynamic read failed, disconnect at 44.981 s. Repeated with static value and successful reads, disconnect at 44.975 s |
| S8 Wi-Fi off | S8 to Mac 40.786 s and S8 to iPhone 45.076 s before 0x08 |

Selected readings from the independent static test, reported by the Android app in elapsed milliseconds

```text
00:26:00.572 Connected
00:26:01.693 Read true at 1121
00:26:09.801 Read true at 9228
00:26:17.901 Read true at 17328
00:26:26.001 Read true at 25428
00:26:34.101 Read true at 33528
00:26:45.537 Read false at 44964
00:26:45.548 Lost 8 after 44975 ms
```

The Android controller reported CONNECTION_TIMEOUT (0x08). In an earlier Tether run the iPhone logged disconnection reason 734 about 40 s after the start of the link. The Android side reported loss about five seconds later. This timing alone cannot identify the particular control transaction. A separate reconnect had TRANSACTION_RESPONSE_TIMEOUT (0x22). The two codes are distinct.

## Reproduce on a comparison device or ROM

Use a test window when nobody needs the forwarded calls. The macOS helper advertises a unique service for 250 seconds. Its static value is 37. The Android app starts scanning automatically and attempts reconnection after loss. Keep the display awake and inspect timestamps. A fresh connection after a drop counts as a failure.

Use a Mac with Xcode command line tools, JDK 17 and Android SDK platform 36. Adjust paths in build.sh for your setup. It uses an ephemeral test certificate for the local rebuild. The supplied check.apk uses the original temporary certificate. Only install one variant. Stop Tether if installed before measuring the independent control.

```sh
bash build.sh
open BLECheck.app
adb install check.apk
adb shell am start -n app.tether.blechecklocal/.Check
adb logcat -v time -s BLECheckLocal:I
```

Allow Bluetooth on the Mac and Nearby Devices on the phone. Observe at least 180 seconds of uninterrupted reads on a single link, then repeat with the screen locked. Stop logcat with Control-C. Remove only the test app and reopen Tether if installed.

```sh
adb uninstall app.tether.blechecklocal
adb shell am start -n app.tether.android.s8/app.tether.ui.MainActivity
```

Next comparison should use a non-Apple peer and the same S8 on a known-good stock software stack. A different system image that reuses the same vendor firmware cannot isolate the controller. Record the HCI revision and patch filename in each run. No firmware flashing is part of this test.
