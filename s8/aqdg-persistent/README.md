# Phone S8 AQDG 2.0

For the tested SM-G950F Semco E32 on build 1793040088 only. Reuses the KernelSU ID tether_s8_aqdg24 so the old trial and this overlay cannot run alongside one another. The 2017 AQDG patch has no independently verified Samsung signature. Use the exact patch.hcd from the local Tether-S8-AQDG24-1.2.zip. The installer checks both firmware hashes.

KernelSU starts service.sh at boot. After boot completion apply.sh waits for idle call audio before cycling an enabled Bluetooth adapter. Expect a short disconnection at boot. The bind mount lives in RAM until reboot. There is no trial timer or continuous Bluetooth logging. An interrupted load leaves a loading marker that disables the module on the next start. A failed revision check triggers rollback. This does not detect later radio crashes.

To revert, disable or remove Phone S8 - AQDG Bluetooth in KernelSU and reboot. Check adb shell dumpsys bluetooth_manager with Bluetooth on. AQDG reports HCI 0xd2 and stock reports 0x195. Phone S8 Receiver is independent.

On 17 December 2026, a reboot with Shell root revoked confirmed HCI 0xd2 before the first unlock. This verifies automatic loading only.
