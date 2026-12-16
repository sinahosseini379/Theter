# Galaxy S8 call audio investigation

16 December 2026, Tehran local time. SM-G950F on LineageOS. No call audio recorded. No phone numbers included.

| Run | Evidence |
|---|---|
| 24.1 simulated | Remote submix. 2 underruns, 0 ms late cuts. No modem involved. |
| 24.1 real call | A callfwd segment reported 24,900 ms trimmed and only 15 speech frames. The later fallback had no injection track. Audio server timeouts started at 23:45:16. |
| 25 real call | setPhoneState started at 23:53:53.746 and the first pending StreamOut HIDL setParameters at 23:53:53.843. The first app UDP codec log was 23:53:54.142. Virtual headphone request at 23:54:01.447. All 1,580 microphone frames arrived before a usable path. Zero downlink frames. |
| Google dialer, Phone force-stopped, helper quit | setPhoneState started at 23:56:26.849. StreamOut HIDL setParameters pending from 23:56:27.022. Audio service timeout 23:56:32.854. Audio server PID changed repeatedly. Phone process absent. Bluetooth HCI 0xfd5a timeout reported at 23:56:47.270. |

Version 25 stages the opt-in Samsung path before PCM capture and shuts it down after closing both streams. The real-call test failed. Audio also stalled with Phone stopped. The timing does not establish that the old Bluetooth firmware, a specific mixer control, or LineageOS alone caused the failure. Previous calls might have left the system in a bad state. Kernel WDMA4 disable timeouts and HAL PCM calls warrant comparison after a clean boot. No direct mixer writes, firmware edits or SELinux policy changes were made for this investigation. Shell root was revoked.
