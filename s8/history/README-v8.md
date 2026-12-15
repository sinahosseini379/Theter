# Tether S8 v8 iPhone experiment
Use with Android S8 Classic v6. Sign the unsigned iPhone IPA with the same sideload account and bundle identifier used for v6. Or open ios/Tether.xcodeproj and use your own signing team and unique bundle identifier from Config/Local.xcconfig.example. Upstream v1.3.8 licensing included.

The IPA is a direct Swift build targeting iOS 17+ with native Observation adaptations. For a direct rebuild place ios under work/tether, place ios7.sh, native.py and package8.py under work and run bash ios7.sh then python3 package8.py there. The standard Xcode project uses upstream Perception. Both use the same voice transport.

Start on the same local route as Android. For a Wi-Fi hotspot test, join the S8 hotspot before opening the two apps. Check Android for UDP offered on swlan0 and UDP Opus 32000. Check iPhone for S8 v7: UDP audio arriving. A network change can require reopening Tether if the S8 address changed. The Android microphone may be live. Bluetooth control is still required.

V7 retries the same UDP endpoint with continuous counters, checks it every 120 ms in calls and defers optional L2CAP upgrades when UDP is healthy. This may use more battery. Playout starts at 80 ms, estimates jitter at the 98th percentile and trims quiet frames more gradually. A 200–220 ms ceiling can cut speech after long stalls. No physical phone test performed.

For the synthetic playout comparison, compile main.swift with ios/TetherCore/Sources/TetherCore/Lock.swift and Playout.swift. Output columns are arrival batch period, v7, mean queue ms, concealed ms, underruns, speech cut ms. No network or audio hardware is exercised.

V8 starts with direct GATT, refreshes an existing TX subscription and sends handshake fragments with a response on writable RX. After a setup timeout the next attempt alternates to PSM discovery and the prior unacknowledged writes. Wake notifications are requested after session authentication. An established Bluetooth control session is still needed for UDP. This does not resolve all possible authentication failures after setup. For the first test use one fresh QR on the S8 if pairing is incomplete, keep both apps open and check for session up over gatt before testing a call. No on-device verification.
