# Tether S8 Classic, experiment 2

Unofficial Android SIM-phone update for Tether S8. Package app.tether.android.s8. Local test signature, version code 1030900. Based on amirwmr/tether v1.3.8 at e0a79c1d222fd45b3e3e0d306cc7b4b80487f3e6.

The Android app no longer initiates an LE GATT client to hold or pulse connections. It no longer requests 2M or connection priority. Incoming BLE, advertising, L2CAP, GATT, the encryption protocol, codecs and stale transport handling remain. The OS or peer can still initiate LE. The Link Log labels are inferred from observed ACL events and do not guarantee the active transport.

## Test

Update the previous S8 test build. Force stop the separate official version if installed. Turn on Bluetooth tethering on the S8 and connect the iPhone manually before opening the iOS app. Use an existing pairing or pair in Tether with a fresh QR code. Check for a session lasting at least two minutes, two-way speech and reconnection after a screen lock. A system Bluetooth connection alone does not prove a Tether session. Background reconnects can be slower.

## Rebuild from the original release

Use JDK 17, Android platform 36 and build tools 36.0.0. See docs/BUILD.md and NOTICE for dependency and licensing details. In the extracted directory run

```sh
git clone --depth 1 --branch v1.3.8 https://github.com/amirwmr/tether.git
git -C tether apply ../S8-Classic.patch
(cd tether/android && ./gradlew :app:assembleRelease :app:testDebugUnitTest)
python3 verify-classic.py tether/android/app/build/outputs/apk/release/app-release.apk
```

New builds signed with a different local key cannot update the provided APK. The verification script checks compiled Android Bluetooth API references, not radio behavior.
