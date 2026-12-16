# DBFW+ Link Loss trial on BLE

16 December 2026 · SM-G950F · LineageOS 23.2 · BCM4361B0 Semco

A temporary shell-side Java client used the Android Bluetooth vendor callback and command interface. A read-only vendor capabilities query succeeded before each experiment. Root was used to verify the controller UART records. The test requested the [stock Samsung Link Loss function](S8-DBFW-Plus.md) for the Tether LE connection. No system libraries were replaced.

| Trial | UART connection start (s) | Request after start | Enable result | Disable result | Link lifetime |
|---|---:|---:|---|---|---:|
| Established connection | 53396.612048 | 16.862 s | 0x0C | 0x0C | 45.090 s |
| Same peer at reconnection | 53465.522811 | 0.820 s | 0x0C | 0x0C | 45.083 s |

Both attempts produced HCI Command Complete with [Command Disallowed](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-54/out/en/architecture,-mixing,-and-conventions/controller-error-codes.html). The requests reached the controller. Neither was accepted. This does not distinguish an unsupported transport from a missing controller prerequisite. No DBFW+ activation was observed.

Both timed out with event 0x76 status 1, all four LMP_cmd bytes zero and disconnect reason 0x08. Two intervening establishment failures (0x3E) were excluded. The next connection started at 53511.416837. No unanswered LL opcode was identified. The separate Mac-side 40-second observation was not remeasured here.

The temporary DEX was removed and absence verified. Shell root was revoked, su became unavailable and SELinux remained enforcing. No firmware, ROM, pairing or persistent Bluetooth setting was changed.
