# Phone v28 BLE recovery on the SM-G950F

## 24-hour v27 baseline

17 Dec 2026 00:43:06 through 18 Dec 00:43:06, Tehran. The logger marked completion 35 seconds after its elapsed-time deadline. There were 534 samples, one log reader, 1,068 receipts, one established link loss and zero observed Bluetooth service crashes. Sample spacing reached 375 seconds. A missing receipt alone cannot establish disconnection. The lock state was reported by the tester at the start and was not continuously recorded.

The 22:36:47.111 disconnect reported status 8. Two direct probes returned status 147 after 30.034 and 31.404 seconds. The waits following these probes were 12.310 and 21.411 seconds. Scanning found the peer in 26 ms. The connection returned at 22:38:22.767 (95.656 s) and the first matched receipt arrived at 22:38:25.441 (98.330 s). The trigger of the initial loss remains unknown. There is no evidence here of a periodic 45-second failure.

## v28 tests on 19 Dec 2026

On timeout of a verified ready session, scan first for two seconds. If hidden, probe the last verified peer. Allow six seconds for a direct probe to connect, retaining the existing setup deadline for service discovery. Explicitly schedule retries. A partial wake lock expires after at most 12 seconds or is released earlier on readiness or stop. Existing trust verification remains mandatory.

| iPhone state | Test start (Tehran) | GATT connected | First matched receipt | Path |
|---|---|---:|---:|---|
| Link visible | 17:47:32.246 | 0.364 s | 2.831 s | scan |
| Locked | 17:48:07.036 | 2.457 s | 4.979 s | scan then direct |

Each run used the DUMP-protected test_reverse_loss command to close the app GATT client and invoke the timeout recovery policy. The adapter remained on with HCI 0xd2. This tests live reconnection and peer confirmation without reproducing the physical cause of the earlier timeout. One sample per state does not establish a maximum recovery time or long-term reliability. No calls or SMS were generated.

At 17:49:04.759 and 17:49:05.138 the locked test session acknowledged further wakes on the same GATT client, over 55 seconds after reconnecting. The Bluetooth service reported zero crashes. Android checks passed for 516 app tests and 99 helper tests.
