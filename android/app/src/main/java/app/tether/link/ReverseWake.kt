package app.tether.link

import android.annotation.SuppressLint
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.Context
import android.os.*
import android.util.Log
import java.util.UUID


/** Optional Android 12+ central role. A peer proves its key before receiving a sealed route. */
@SuppressLint("MissingPermission")
internal class ReverseWake(private val ctx: Context) {
    private val service = UUID.fromString("fc579618-93fb-4570-8dcb-825bd830bfa2")
    private val channel = UUID.fromString("fb510800-4ca2-4e31-b22f-9ada0d91029a")
    private val handler = Handler(Looper.getMainLooper())
    private var scan: BluetoothLeScanner? = null
    private var link: BluetoothGatt? = null
    private var pipe: BluetoothGattCharacteristic? = null
    private var secret: ByteArray? = null
    private val cccd = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    private val delivery = WakeDelivery()
    private var connected = false
    private var ready = false
    private var subscribed = false
    private var attempt = 0L
    private var second: ByteArray? = null
    private var enabled = false
    private var next = 0L
    private val recovery = WakeRecovery<BluetoothDevice>()
    private val lastDevice get() = recovery.peer
    private var recoveryLock: PowerManager.WakeLock? = null
    private fun releaseRecoveryLock() {
        runCatching { recoveryLock?.let { if (it.isHeld) it.release() } }
        recoveryLock = null
    }
    private fun lost(status: Int) {
        recovery.lost(status)
        if (!recovery.fastDiscovery) return
        releaseRecoveryLock()
        recoveryLock = runCatching {
            ctx.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Phone:BleRecovery")
                .apply { acquire(12_000L) }
        }.getOrNull()
    }
    private val retryKnownPeer = Runnable {
        if (enabled && link == null && scan != null && lastDevice != null) {
            stopScan()
            recovery.scanExpired()
            poll()
        }
    }
    private val hints get() = LinkService.running?.pan?.hints
    private fun note(msg: String) { Log.i("Tether", "Reverse: $msg") }
    private fun stopScan() {
        handler.removeCallbacks(retryKnownPeer)
        val previous = activeScanner
        activeScanner = null
        if (previous != null) runCatching { scan?.stopScan(previous) }
        scan = null
    }
    private val reconnect = Runnable { poll() }
    private fun schedule(delay: Long) {
        handler.removeCallbacks(reconnect)
        next = SystemClock.elapsedRealtime() + delay
        if (enabled) handler.postDelayed(reconnect, delay)
    }
    private fun close() {
        val retry = enabled && lastDevice != null
        val old = link
        link = null
        pipe = null
        secret = null
        delivery.disconnected()
        second = null
        connected = false
        if (ready) Health.set(ctx,"ble",false)
        ready = false
        subscribed = false
        runCatching { old?.disconnect() }
        runCatching { old?.close() }
        schedule(if (retry) 200 else 4000)
    }
    fun stop(radioOff: Boolean) { handler.post {
        enabled = false
        releaseRecoveryLock()
        stopScan()
        close()
        recovery.stop(radioOff)
        if (!radioOff) delivery.clear()
    } }
    fun start() { handler.post {
        enabled = true
        next = 0L
        poll()
    } }
    fun poll() { handler.post {
        if (!enabled || Build.VERSION.SDK_INT < 31 || link != null || scan != null ||
            SystemClock.elapsedRealtime() < next || hints?.packet?.isNotEmpty() != true ||
            ctx.checkSelfPermission(android.Manifest.permission.BLUETOOTH_SCAN) != 0) return@post
        runCatching {
            val last = lastDevice
            if (last != null && recovery.takeDirectAttempt()) {
                note("retrying verified peer")
                connect(last, direct = true)
                return@post
            }
            val s = ctx.getSystemService(BluetoothManager::class.java).adapter?.bluetoothLeScanner ?: return@post
            val scanner = newScanner()
            activeScanner = scanner
            scan = s
            s.startScan(listOf(ScanFilter.Builder().setServiceUuid(ParcelUuid(service)).build()),
                ScanSettings.Builder().setScanMode(if (recovery.fastDiscovery) ScanSettings.SCAN_MODE_LOW_LATENCY else ScanSettings.SCAN_MODE_BALANCED).build(), scanner)
            // iOS hides service UUIDs from Android while advertising in the background.
            if (last != null) handler.postDelayed(retryKnownPeer, recovery.scanMillis)
            note("scanning")
        }.onFailure { scanFailed("scan unavailable") }
    } }
    private fun scanFailed(reason: String) {
        stopScan()
        note(reason)
        if (lastDevice != null) recovery.scanExpired()
        schedule(if (lastDevice == null) 10_000 else 1000)
    }
    private var activeScanner: ScanCallback? = null
    private fun newScanner(): ScanCallback = object : ScanCallback() {
        override fun onScanFailed(errorCode: Int) { handler.post { if (activeScanner === this) scanFailed("scan error $errorCode") } }
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            handler.post {
                if (activeScanner !== this || scan == null || !enabled || link != null) return@post
                stopScan()
                if (recovery.fastDiscovery) recovery.scanExpired()
                note("found")
                connect(result.device)
            }
        }
    }
    private fun connect(device: BluetoothDevice, direct: Boolean = false) {
        val g = runCatching { device.connectGatt(ctx, false, callbacks, BluetoothDevice.TRANSPORT_LE) }.getOrNull()
        if (g == null) { schedule(1000); return }
        link = g
        if (direct) handler.postDelayed({
            if (link === g && !connected) { note("direct probe expired"); close() }
        }, 6000)
        handler.postDelayed({ if (link === g && !ready) { note("setup expired"); close() } }, 18000)
    }
    private fun step(g: BluetoothGatt, action: () -> Boolean) {
        handler.post {
            if (link === g && !runCatching(action).getOrDefault(false)) close()
        }
    }
    private val callbacks = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) = step(g) {
            note("state $newState status $status")
            if (status != 0 || newState != BluetoothProfile.STATE_CONNECTED) {
                if (ready && secret != null) lost(status)
                return@step false
            }
            connected = true
            // Keep both directions on the S8's legacy LE PHY.
            runCatching { g.setPreferredPhy(BluetoothDevice.PHY_LE_1M_MASK,
                BluetoothDevice.PHY_LE_1M_MASK, BluetoothDevice.PHY_OPTION_NO_PREFERRED) }
            g.discoverServices()
        }
        override fun onPhyUpdate(g: BluetoothGatt, txPhy: Int, rxPhy: Int, status: Int) {
            note("PHY $txPhy/$rxPhy status $status")
        }
        override fun onServicesDiscovered(g: BluetoothGatt, status: Int) = step(g) {
            note("services $status")
            pipe = g.getService(service)?.getCharacteristic(channel)
            status == 0 && pipe != null && g.readCharacteristic(pipe!!)
        }
        @Deprecated("Compatibility with API 31")
        override fun onCharacteristicRead(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) =
            accept(g, c.value ?: byteArrayOf(), status)
        override fun onCharacteristicRead(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray, status: Int) =
            accept(g, value, status)
        override fun onDescriptorWrite(g: BluetoothGatt, d: BluetoothGattDescriptor, status: Int) = step(g) {
            if (d.uuid != cccd || d.characteristic.uuid != channel || status != 0) return@step false
            note("receipt subscription active")
            startDelivery(true)
        }
        @Deprecated("Compatibility with API 31")
        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic) =
            received(g, c, c.value ?: byteArrayOf())
        override fun onCharacteristicChanged(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) =
            received(g, c, value)
        override fun onCharacteristicWrite(g: BluetoothGatt, c: BluetoothGattCharacteristic, status: Int) = step(g) {
            val rest = second
            second = null
            if (status == 0 && rest != null) return@step writePart(g, c, rest)
            if (status != 0) return@step false
            delivery.written()
            send()
        }
    }
    private fun received(g: BluetoothGatt, c: BluetoothGattCharacteristic, value: ByteArray) {
        handler.post {
            if (link === g && c.uuid == channel && delivery.confirm(value)) {
                note("receipt matched")
                if (!runCatching { send() }.getOrDefault(false)) close()
            }
        }
    }
    private fun accept(g: BluetoothGatt, value: ByteArray, status: Int) = step(g) {
        note("challenge ${value.size} status $status")
        if (status != 0 || value.size != 48) return@step false
        secret = hints?.reverseSecret(value)
        if (secret != null) recovery.verified(g.device)
        if (secret == null) return@step false
        // Older iPhone builds support writes only. Subscribe only after peer verification.
        val c = pipe ?: return@step false
        val descriptor = c.getDescriptor(cccd)
        if (descriptor != null && c.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0) {
            if (!g.setCharacteristicNotification(c, true)) return@step false
            descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
            return@step g.writeDescriptor(descriptor)
        }
        startDelivery(false)
    }
    private fun startDelivery(notify: Boolean): Boolean {
        releaseRecoveryLock()
        Health.set(ctx,"ble",true)
        ready = true
        subscribed = notify
        if (delivery.pending) note("resuming queued wake")
        delivery.enqueue()
        return send()
    }
    // DUMP-only test path. Exercise recovery without toggling the system adapter.
    fun testLoss() { handler.post {
        if (ready && secret != null && enabled && link != null) {
            note("test loss")
            lost(8)
            close()
        } else note("test skipped")
    } }
    fun wake() { handler.post {
        if (!enabled) return@post
        delivery.enqueue()
        if (ready && !runCatching { send() }.getOrDefault(false)) close()
    } }
    private fun send(): Boolean {
        if (!ready || !delivery.pending || delivery.inFlight) return true
        val g = link ?: return false
        val c = pipe ?: return false
        val bytes = hints?.reverseFrame(secret ?: return false) ?: return false
        delivery.begin(bytes.copyOf(12), subscribed)
        val current = ++attempt
        handler.postDelayed({
            if (g === link && current == attempt && delivery.inFlight) {
                note("unconfirmed wake, reconnecting")
                close()
            }
        }, 6000)
        second = bytes.copyOfRange(20, 40)
        return writePart(g, c, bytes.copyOfRange(0, 20))
    }
    private fun writePart(g: BluetoothGatt, c: BluetoothGattCharacteristic, bytes: ByteArray): Boolean {
        c.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        c.value = bytes
        return g.writeCharacteristic(c)
    }
}
