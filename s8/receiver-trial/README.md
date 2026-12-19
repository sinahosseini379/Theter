# Phone S8 Receiver 1.0

The directory keeps its development name. The release module runs at boot on the tested SM-G950F, SDK 36 and Exynos8895-Madera. Use Phone v27 or v28 with the helper and the experimental second Samsung audio route enabled. Avoid real headsets during verification. The module does not request root for Phone or require Shell to keep root.

The helper replaces a short lease under /data/local/tmp every 400 ms during a bridged session. The service checks owner, file type and age, then reads and controls only HPOUT3 Digital Switch. A local process running as shell could also produce a lease. It is not proof of the remote caller's identity. The service saves the previous state for the current boot before disabling the receiver. Normal cleanup removes the lease. On lease expiry the service attempts to restore the saved state after about two seconds. A service crash can leave the earpiece silent. Disable the module and reboot if audio fails to return.

The phone microphone may remain active. Test both directions with a consenting caller, keeping devices apart. See the [test record](../research/README.md).
