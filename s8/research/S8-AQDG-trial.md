# Galaxy S8 Semco firmware trial

16 December 2026, Tehran. SM-G950F LineageOS 23.2, Tether S8 and iPhone 16 Pro. See S8-AQDG-comparison.json for archive sources and hashes. DZE9 and DUD1 matched the live Semco patch and 64-bit Bluetooth vendor library. DVG4 also matched in the prior comparison.

Only the AQDG E32 Semco HCD was tested. The Android 7 vendor library was inspected offline. The original LineageOS kernel, loader and Bluetooth stack remained in place. KernelSU allowed a temporary single-file bind mount from RAM during controller initialization. The mount was removed after startup. The controller revision changed from 0x0195 to 0x00D2 and back. LMP subversion stayed 0x411A.

| Observation | Evidence |
|---|---|
| Prior baseline | Repeated 45 s losses with reason 0x08 on Samsung |
| AQDG | UART handle 0x0040 from 72185.028318 to 72296.580952, 111.553 s, ended with 0x16 |
| Application | Connected 22:04:55.903, receipt 22:04:58.767 and two at 22:06:03.232 and .304. Last confirmed exchange about 67 s after connection |
| Locked interval | Retry at 22:06:28.278. Setup expired at 22:06:46.300 and 22:07:11.988. No later AQDG receipt observed |
| Restored baseline | UART 72415.152585 to 72460.232933, 45.080 s, reason 0x08. Tether confirmed receipt after reconnect at 22:09:34.628 |

The single AQDG trial did not reproduce the 45 s controller timeout. A radio link can outlive a working application session. Lock timing, retries and one sample limit causal conclusions. This run did not identify a specific missing Link Layer response or verify sustained background operation.

Original firmware hash and revision restored, temporary file absent, mount absent, Bluetooth on, SELinux enforcing, Shell UID 2000 with su unavailable. No persistent module installed.
