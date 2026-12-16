# Samsung S8 DBFW+ capability check and recovery experiment

16 December 2026 · SM-G950F · BCM4361B0 Semco · LineageOS 23.2

The stock [Samsung Bluetooth library reference](https://github.com/leddaz-dump-stash/samsung_dreamlte_dump/blob/0f55ff8892ba01f11b7f71865a1c8c51d13759fa/system/lib64/libbluetooth.so) queries Samsung vendor capabilities separately from the standard Android capability query. The stock response parser copies at most 15 bytes into zero-initialized storage. Byte 0 is status, byte 7 is DBFW and byte 11 is DBFW+ (zero-based). The latter is stored at 0x57e9c0 and compared against 1 in the classic Link Loss path.

The read-only query on the live S8 returned 12 bytes, status 0, DBFW 3 and DBFW+ 1. This is general capability evidence. No BLE enable prerequisite was identified. The [stock transport check](S8-DBFW-Plus.md) precedes this flag. The [two actual BLE attempts](S8-DBFW-BLE-Trial.md) received Command Disallowed. The temporary query tool was removed. No persistent Bluetooth setting changed.

## Recovery build

The previous implementation stopped direct attempts after two failures. Android cannot rely on seeing the advertised service UUID in [iOS peripheral background mode](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/CoreBluetoothBackgroundProcessingForIOSApps/PerformingTasksWhileYourAppIsInTheBackground.html). The experimental build interleaves filtered scanning with a direct retry at the last authenticated address after 10, 30, 60 and then 120 seconds of scanning. Each new connection must authenticate. Address rotation and iOS suspension can still prevent recovery.

76 Android link tests passed. The S8 v20 and experimental builds use the same signing certificate and version code. The original APK matched the installed package before the update. The experimental build initially failed to establish a link, then discovered the iPhone again and received two matched receipts at 15:56:37 and 15:56:38.

## Locked iPhone observations

| S8 disconnect | Tether receipt | Gap in seconds |
|---|---|---:|
| 15:57:19.243 | 15:57:22.856 | 3.613 |
| 15:58:04.751 | 15:58:08.349 | 3.598 |
| 15:58:50.196 | 15:58:53.536 | 3.340 |

All three losses had reason 0x08. First direct retries succeeded so the extended recovery schedule was exercised only in unit tests. These are matched application receipts, not live calls or SMS delivery tests. The underlying disconnect persists. Shell superuser remained unavailable. The experimental build remains installed. The previous APK is byte-identical to the saved Tether-S8-Classic-v20.apk. The recovery patch passed git apply --reverse --check.
