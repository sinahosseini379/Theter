// The CoreBluetooth central exists on Apple platforms only; everything else in TetherCore builds everywhere.
#if canImport(CoreBluetooth)
import CoreBluetooth
import Network
import CryptoKit
import Foundation

public enum TetherUUID {
    public static let service = CBUUID(string: "5ABF5C3C-2BF1-4B1C-9E8E-5D153F835BD5")
    public static let psm = CBUUID(string: "6C0D1EB1-67F4-4181-9752-9CC90D6EFF88")
    public static let rx = CBUUID(string: "214E1CD9-F397-4A0F-BB6C-ED1D8C7A38A5")
    public static let tx = CBUUID(string: "7BA52139-0888-4234-A49D-0271E0F2A647")
    public static let wake = CBUUID(string: "9A3F1C52-7E0B-4D8A-B1E6-2C5D4F7A8E31")
}

/// Where the link keeps its long-term state (Keychain on iOS, a file for the Mac test tool).
public protocol IdentityStore: AnyObject {
    /// Our static P-256 private key (raw 32 bytes), created on first use.
    func staticKey() -> P256.KeyAgreement.PrivateKey
    var peerKey: Data? { get set }
    var peerName: String? { get set }
    var peripheralID: UUID? { get set }
}

public protocol TetherLinkDelegate: AnyObject {
    func link(_ link: TetherLink, didChange state: TetherLink.State)
    func link(_ link: TetherLink, didReceive header: MessageHeader, data: Data)
    func link(_ link: TetherLink, didReceiveAudio frame: AudioFrame)
    func link(_ link: TetherLink, didFail reason: String)
}

/// BLE central side of the Tether link: discovery, L2CAP (or GATT fallback), handshake, sealed records,
/// keepalive and endless reconnect. All work happens on `queue`; delegate calls arrive on `queue`.
public final class TetherLink: NSObject {
    public enum State: Equatable, Sendable {
        case poweredOff, unauthorized, unpaired, searching, connecting, handshaking
        case connected(transport: String)

        public var isConnected: Bool { if case .connected = self { return true } else { return false } }
    }

    public weak var delegate: TetherLinkDelegate?
    public let queue: DispatchQueue
    public private(set) var state: State = .unpaired { didSet { if state != oldValue { delegate?.link(self, didChange: state) } } }
    public var log: (String) -> Void = { print("[link] \($0)") }

    #if os(iOS) || V9_TEST
    private let networkFirst = true
    #else
    private let networkFirst = false
    #endif

    // Only the link queue changes ownership of the session. Route discovery may
    // still deliver wake events, but cannot open a competing GATT client.
    private var fallback = DirectLinkPolicy()
    private var routeTimer: DispatchWorkItem?
    private var networkMode: Bool { networkFirst && !fallback.direct }
    private func disarmRouteTimer() {
        routeTimer?.cancel()
        routeTimer = nil
    }
    private func armRouteTimer() {
        #if os(iOS)
        guard networkFirst, routeTimer == nil, isPaired, pairing == nil, !state.isConnected else { return }
        let direct = fallback.direct
        let interval = fallback.delay(wifiUnavailable:wifiSnapshot?.status == .unsatisfied)
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.fallback.direct == direct else { return }
            self.routeTimer = nil
            let action = self.fallback.expired(paired:self.isPaired, pairing:self.pairing != nil,
                connected:self.state.isConnected, setup:direct ? self.settingUp : self.transport != "none",
                wifiUnavailable:self.wifiSnapshot?.status == .unsatisfied)
            switch action {
            case .wait: self.armRouteTimer()
            case .stay: break
            case .bluetooth: self.beginDirect()
            case .network: self.backToNetwork()
            }
        }
        routeTimer = item
        queue.asyncAfter(deadline:.now()+interval,execute:item)
        #endif
    }

    #if os(iOS)
    private func beginDirect() {
        guard networkMode, isPaired, pairing == nil, !state.isConnected else { return }
        log("S8 v41: no network session, trying direct BLE")
        retryItem?.cancel(); retryItem = nil
        if tcp != nil && !hosts.isEmpty { index = (index + 1) % hosts.count }
        disconnect(reason:"network unavailable")
        fallback.begin()
        state = .searching
        discovery?.setDirect(true)
        directNext = false
        failures.removeAll()
        if central == nil {
            central = CBCentralManager(delegate:self,queue:queue,
                options:[CBCentralManagerOptionShowPowerAlertKey:false])
        } else if central.state == .poweredOn {
            startIfReady()
        } else if central.state != .unknown && central.state != .resetting {
            backToNetwork()
            return
        }
        armRouteTimer()
    }

    private func endDirect() {
        disarmRouteTimer()
        retryItem?.cancel(); retryItem = nil
        connectWatchdog?.cancel(); connectWatchdog = nil
        if fallback.direct {
            if central?.state == .poweredOn { central.stopScan() }
            disconnect(reason:"end direct attempt")
            fallback.end()
            discovery?.setDirect(false)
        }
    }

    private func backToNetwork() {
        guard fallback.direct, !state.isConnected, isPaired else { return }
        endDirect()
        state = .searching
        if let latest = nextRoutes { hosts = latest; nextRoutes = nil; index = 0 }
        // Keep the address cursor across unsuccessful attempts so saved
        // networks beyond the first two are also tried.
        if !hosts.isEmpty { index %= hosts.count }
        startTCP()
    }
    #endif

    private var tcp: NWConnection?
    private var hosts: [String] = []
    private var index = 0
    private var queuedBytes = 0
    private let defaultsKey = "S8.v9.hosts"

    #if os(iOS)
    private var discovery: RouteDiscovery?
    private var restoration: String?
    private var wifiPath: NWPathMonitor?
    public var onWakeStatus: ((String) -> Void)?
    private var wifiSnapshot: NWPath?
    private var nextRoutes: [String]?

    private func startDiscovery() {
        guard discovery == nil, isPaired, pairing == nil else { return }
        let d = RouteDiscovery(queue: queue, store: store, restoreID: restoration)
        discovery = d
        d.log = { [weak self] in self?.log($0) }
        d.onStatus = { [weak self] in self?.onWakeStatus?($0) }
        d.onRoutes = { [weak self] addresses in
            guard let self, !addresses.isEmpty, self.isPaired, self.pairing == nil else { return }
            let routes = RouteDiscovery.ordered(RoutePacket.candidates(addresses, history: self.hosts), path: self.wifiSnapshot)
            if self.fallback.direct {
                self.nextRoutes = routes
                return
            }
            if self.state.isConnected {
                self.nextRoutes = routes
                if !addresses.contains(self.hosts[self.index % self.hosts.count]) { self.wokenByPhone() }
                return
            }
            if self.hosts == routes {
                if self.tcp == nil { self.startTCP() }
                return
            }
            if self.tcp != nil, !self.hosts.isEmpty, let current = routes.firstIndex(of: self.hosts[self.index % self.hosts.count]),
               addresses.contains(routes[current]) {
                self.hosts = routes
                self.index = current
                return
            }
            self.nextRoutes = nil
            self.retryItem?.cancel()
            self.disconnect(reason: "updated network addresses")
            self.hosts = routes
            self.index = 0
            self.startTCP()
        }
        d.onWake = { [weak self] in self?.wokenByPhone() }
        d.browse(!state.isConnected)
        let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
        wifiPath = monitor
        monitor.pathUpdateHandler = { [weak self, weak monitor] path in
            guard let self, let monitor, monitor === self.wifiPath else { return }
            let previous = self.wifiSnapshot?.status
            self.wifiSnapshot = path
            if self.fallback.direct {
                if previous == .unsatisfied && path.status == .satisfied && !self.state.isConnected && !self.settingUp {
                    self.backToNetwork()
                }
                return
            }
            if path.status == .unsatisfied && previous != .unsatisfied && !self.state.isConnected {
                self.disarmRouteTimer()
                self.armRouteTimer()
            }
            self.log("S8: Wi-Fi " + String(describing: path.status))
            if path.status == .satisfied {
                let ranked = RouteDiscovery.ordered(self.hosts, path: path)
                if self.pairing == nil && !self.state.isConnected && !self.hosts.isEmpty &&
                   ranked.first != self.hosts[self.index % self.hosts.count] && ranked != self.hosts {
                    self.retryItem?.cancel()
                    self.disconnect(reason: "Wi-Fi subnet changed")
                    self.hosts = ranked
                    self.index = 0
                }
                self.discovery?.refresh(path: path, reset: true)
                self.wokenByPhone()
            } else if self.state.isConnected { self.wokenByPhone() }
        }
        monitor.start(queue: queue)
    }

    private func stopDiscovery() {
        wifiPath?.cancel()
        wifiPath = nil
        wifiSnapshot = nil
        discovery?.stop()
        discovery = nil
        nextRoutes = nil
    }
    #endif

    private func startTCP() {
        guard networkMode else { return }
        armRouteTimer()
        guard isPaired else { state = .unpaired; return }
        #if os(iOS)
        startDiscovery()
        if !state.isConnected && tcp == nil { discovery?.refresh(path: wifiSnapshot) }
        #endif
        guard !hosts.isEmpty else { state = .searching; log("S8 v10: scan the network QR"); return }
        guard tcp == nil else { return }
        let host = hosts[index % hosts.count]
        guard PairingCode.privateHost(host), let ip = IPv4Address(host) else { return }
        let options = NWProtocolTCP.Options()
        options.noDelay = true
        options.enableKeepalive = true
        options.keepaliveIdle = 10
        options.keepaliveInterval = 3
        options.keepaliveCount = 3
        let config = NWParameters(tls: nil, tcp: options)
        config.prohibitedInterfaceTypes = [.cellular]
        #if os(iOS)
        if wifiSnapshot?.status == .satisfied { config.requiredInterfaceType = .wifi }
        #endif
        let c = NWConnection(host: .ipv4(ip), port: 41783, using: config)
        tcp = c
        settingUp = true
        state = .connecting
        log("S8 v10: TCP route \(index % hosts.count + 1)/\(hosts.count)")
        c.stateUpdateHandler = { [weak self,weak c] status in
            guard let self, let c, self.tcp === c else { return }
            switch status {
            case .ready:
                guard self.transport == "none" else { return }
                self.readTCP(c)
                self.openTransport("tcp")
            case .failed(let e): self.failAndRetry("TCP failed: " + e.localizedDescription)
            case .waiting(let e) where self.state.isConnected: self.failAndRetry("TCP route lost: " + e.localizedDescription)
            case .waiting(let e): self.log("S8 v10: TCP waiting " + e.localizedDescription)
            default: break
            }
        }
        queue.asyncAfter(deadline: .now() + (hosts.count > 1 ? 2.5 : 5)) { [weak self,weak c] in
            guard let self, let c, self.tcp === c, self.transport == "none" else { return }
            self.failAndRetry("TCP connect timeout")
        }
        queue.asyncAfter(deadline: .now() + 15) { [weak self,weak c] in
            guard let self, let c, self.tcp === c, self.settingUp else { return }
            self.failAndRetry("TCP handshake timeout")
        }
        c.start(queue: queue)
    }

    private func readTCP(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self,weak c] data, _, ended, error in
            guard let self, let c, self.tcp === c else { return }
            if let data, !data.isEmpty { self.received(data) }
            guard self.tcp === c else { return }
            if ended || error != nil { self.failAndRetry("TCP closed"); return }
            self.readTCP(c)
        }
    }

    private let store: IdentityStore
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var pairing: PairingCode?
    /// Other Tether phones nearby that rejected this iPhone: ignored for a while ([ForeignPeripherals], #88).
    private var foreign = ForeignPeripherals()
    /// The characteristics are looked up again for a session kept across a services change (no new setup).
    private var refreshingCharacteristics = false
    /// Rejects seen in the current pairing attempt, and the timer that reports an expired code if no other phone
    /// takes the pairing after the first one refused.
    private var pairingRejects = 0
    private var pairingRejectTimer: DispatchWorkItem?
    private var channel: CBL2CAPChannel?
    private var rxChar: CBCharacteristic?
    private var txChar: CBCharacteristic?
    private var wakeChar: CBCharacteristic?
    private var resettingTX = false
    private var waitingWrite = false
    private var setupStep = "services"
    private var directNext = true
    private var directAttempt = false
    private var transport = "none"
    private var reader = RecordReader()
    private var outBuffer = Data()
    private var handshake: CentralHandshake?
    private var session: SecureSession?
    /// When bytes last arrived from the Android phone (a wake checks that the session still answers).
    private var lastReceivedAt = Date.distantPast
    private var keys: SessionKeys?
    /// Request ids, taken from any thread without waiting for the link queue (`send` is called from the main thread,
    /// and a `queue.sync` there waited behind whatever the link queue was doing, e.g. a big sync page).
    private let ids = RequestIds()
    private var keepalive: DispatchSourceTimer?
    private var l2capTimer: DispatchWorkItem?
    /// L2CAP open failed on this connection and the session runs over GATT: [L2capUpgrade] tries L2CAP again.
    private var l2capOpenFailed = false
    private var upgradeTries = 0
    private var upgradeItem: DispatchWorkItem?
    /// A call is up (ringing, dialing, active or held): the session is not restarted to try L2CAP again meanwhile.
    private var callsUp = false
    /// The app tells the link whether any call is up (after every call change), so it never restarts the session to
    /// try L2CAP again during a call.
    public func setCallsUp(_ up: Bool) { queue.async { self.callsUp = up; self.voice?.calling = up } }
    private var audioBacklog = 0
    /// Round trip of the last keep-alive ping over the link, in ms (nil until one came back).
    public private(set) var lastRoundTripMs: Int?
    /// Measures the round trip now (call start), without waiting for the 25 s keep-alive.
    public func measureRoundTrip() { queue.async { if self.session != nil { self.sendNow(MsgType.ping, PingBody(ts: Int64(Date().timeIntervalSince1970 * 1000))) } } }

    /// - Parameters:
    ///   - store: Where the link keeps its identity and the paired phone.
    ///   - restoreID: CoreBluetooth state-restoration identifier (iOS background relaunch).
    ///   - queue: The queue all link work and every delegate call runs on.
    public init(store: IdentityStore, restoreID: String? = nil, queue: DispatchQueue = DispatchQueue(label: "tether.link", qos: .userInitiated)) {
        self.store = store
        self.queue = queue
        super.init()
        if networkMode {
            #if os(iOS)
            restoration = restoreID
            #endif
            hosts = (UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []).filter(PairingCode.privateHost)
            queue.async { [weak self] in self?.startTCP() }
            return
        }
        var opts: [String: Any] = [CBCentralManagerOptionShowPowerAlertKey: true]
        #if os(iOS)
        if let restoreID { opts[CBCentralManagerOptionRestoreIdentifierKey] = restoreID }
        #endif
        central = CBCentralManager(delegate: self, queue: queue, options: opts)
    }

    public var isPaired: Bool { store.peerKey != nil }

    // MARK: - Public API (any thread)

    public func pair(with code: PairingCode) {
        queue.async {
            self.log("pairing with \(code.deviceName)")
            if self.networkFirst {
                guard !code.lan.isEmpty else {
                    self.delegate?.link(self, didFail: "Enable Shared Wi-Fi or tethering on Android and scan the TCP QR.")
                    return
                }
                self.retryItem?.cancel()
                #if os(iOS)
                self.endDirect()
                self.stopDiscovery()
                #endif
                if self.store.peerKey != code.peripheralKey { self.store.peripheralID = nil }
                let history = self.store.peerKey == code.peripheralKey ? self.hosts : []
                self.hosts = RoutePacket.candidates(code.lan, history: history)
                self.index = 0
                self.failures.removeAll()
                UserDefaults.standard.removeObject(forKey: self.defaultsKey)
            }
            self.pairing = code
            self.foreign.clear()
            self.pairingRejects = 0
            self.pairingRejectTimer?.cancel(); self.pairingRejectTimer = nil
            self.store.peerKey = code.peripheralKey
            self.store.peerName = code.deviceName
            if !self.networkMode { self.store.peripheralID = nil }
            self.disconnect(reason: "pairing")
            self.startIfReady()
        }
    }

    public func unpair() {
        queue.async {
            if self.state.isConnected { self.sendNow(MsgType.unpair, Empty()) }
            self.queue.asyncAfter(deadline: .now() + 0.3) {
                #if os(iOS)
                self.endDirect()
                self.stopDiscovery()
                #endif
                self.store.peerKey = nil
                self.store.peerName = nil
                self.hosts.removeAll()
                UserDefaults.standard.removeObject(forKey: self.defaultsKey)
                self.store.peripheralID = nil
                self.pairing = nil
                self.disconnect(reason: "unpaired")
                self.central?.stopScan()
                self.state = .unpaired
            }
        }
    }

    /// Sends a control message; returns the request id (use it to match `re` in replies). `re`: this answers the
    /// Android phone's request with that id (extensions, protocol §7).
    @discardableResult
    public func send<B: Encodable>(_ type: String, _ body: B, expectReply: Bool = false, re: Int? = nil) -> Int {
        let id = ids.next()
        queue.async { self.sendNow(type, body, id: expectReply ? id : nil, re: re) }
        return id
    }

    private var voice: LanVoice?
    public func sendAudio(_ frame: AudioFrame) {
        queue.async {
            guard self.state.isConnected, let session = self.session else { return }
            if self.voice?.audio(frame.encoded()) == true { return }
            // Drop-late: if the transport is backed up by more than ~100 ms of audio, skip this frame.
            if self.queuedBytes > 4096 || self.outBuffer.count > 4096 || self.audioBacklog > 5 { return }
            guard let r = try? session.seal(channel: Proto.channelAudio, frame.encoded()) else { return }
            self.write(r.encoded())
        }
    }

    // MARK: - Internals

    private func sendNow<B: Encodable>(_ type: String, _ body: B, id: Int? = nil, re: Int? = nil) {
        guard state.isConnected, let session else { return }
        do {
            let data = try Control.encode(type, body, id: id, re: re)
            // A record body holds at most 65534 bytes (seal adds 16): refuse instead of crashing in encoded().
            guard data.count <= 65_000 else { log("send \(type) refused: \(data.count) bytes is over the record limit"); return }
            write(try session.seal(channel: Proto.channelControl, data).encoded())
        } catch {
            log("send \(type) failed: \(error)")
        }
    }

    private static func phase(_ p: CBPeripheral?) -> LinkStart.Phase {
        guard let p else { return .none }
        switch p.state {
        case .connecting: return .connecting
        case .connected: return .connected
        case .disconnecting: return .disconnecting
        default: return .disconnected
        }
    }

    private func startIfReady() {
        if networkMode { startTCP(); return }
        if fallback.direct { armRouteTimer() }
        let busy = settingUp || session != nil || handshake != nil || channel != nil || transport != "none"
        switch LinkStart.step(poweredOn: central.state == .poweredOn, paired: isPaired, held: Self.phase(peripheral), sessionOrSetup: busy) {
        case .notReady, .waitForConnect, .keep: return
        case .unpaired: state = .unpaired; return
        case .resume:
            // Restored by iOS (relaunch after suspension/termination) still connected, but our L2CAP
            // channel and session died with the old process: set them up again.
            if let p = peripheral {
                settingUp = true
                log("resuming restored connection")
                state = .connecting
                p.delegate = self
                armSetupWatchdog()
                p.discoverServices([TetherUUID.service])
            }
            return
        case .connect: break
        }
        if let id = store.peripheralID, !foreign.ignores(id,now:Date()), let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            log("pending connect to known peripheral \(id)")
            connect(p)
        }
        // Scan as well: the identifier changes until bonding, and after a reset of the Android phone's Bluetooth.
        if peripheral == nil || pairing != nil {
            state = .searching
        }
        central.scanForPeripherals(withServices: [TetherUUID.service], options: nil)
    }

    /// The app came to the foreground. Without a session, start over: a pending connect iOS has not completed (for
    /// example issued while the Android phone held its own LE link) is cancelled and issued again, with a scan, and
    /// the back-off from earlier failures is forgotten: opening the app must link within seconds.
    public func appBecameActive() {
        queue.async { [self] in
            #if os(iOS)
            if !self.state.isConnected { self.discovery?.refresh(path: self.wifiSnapshot, reset: true) }
            #endif
            if self.fallback.direct && self.state.isConnected { self.wokenByPhone(); return }
            if let c = self.tcp, self.state.isConnected {
                let sent = Date()
                self.sendNow(MsgType.ping, PingBody(ts: Int64(sent.timeIntervalSince1970 * 1000)))
                self.queue.asyncAfter(deadline: .now() + 6) { [weak self,weak c] in
                    guard let self, let c, self.tcp === c, self.lastReceivedAt < sent else { return }
                    self.failAndRetry("TCP silent on foreground")
                }
            } else { self.connectAfresh("app active without a session: connecting afresh") }
        }
    }

    private func connectAfresh(_ why: String) {
        queue.async {
            guard self.isPaired, self.session == nil, !self.settingUp else { return }
            self.log(why)
            self.failures.removeAll(); self.retryItem?.cancel(); self.retryItem = nil
            self.renewPendingConnect()
            self.startIfReady()
        }
    }

    /// A connect still pending after 10 s while the app runs is renewed (the timer does not run while suspended).
    private var connectWatchdog: DispatchWorkItem?

    /// didConnect came for the current connect (a nil-error disconnect before it is our own cancellation).
    private var connectedThisAttempt = false

    /// Cancels a pending connect and forgets its peripheral at once (LinkStart.renew): CoreBluetooth may report it as
    /// connecting for a while after the cancel, and a held one made startIfReady wait for a connect that never came.
    /// Its late disconnect (no error, never connected) is recognised as our own cancellation.
    private func renewPendingConnect() {
        let r = LinkStart.renew(Self.phase(peripheral))
        if r.cancel, let p = peripheral { central.cancelPeripheralConnection(p) }
        if r.forget { peripheral = nil; connectedThisAttempt = false }
    }

    private func connect(_ p: CBPeripheral) {
        peripheral = p
        p.delegate = self
        state = .connecting
        if p.state != .connected { connectedThisAttempt = false }
        connectWatchdog?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, let cur = self.peripheral, cur.state == .connecting, !self.settingUp, self.session == nil else { return }
            self.log("connect still pending after 10 s: renewing")
            self.renewPendingConnect()
            self.startIfReady()
        }
        connectWatchdog = w
        queue.asyncAfter(deadline: .now() + 10, execute: w)
        // Never times out: iOS keeps it pending until the Android phone is in range, also while we are suspended.
        // No CBConnectPeripheralOptionEnableAutoReconnect: without the isReconnecting delegate variant iOS
        // rejects the connect with "One or more parameters were invalid". Our own retry re-issues connect().
        central.connect(p, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: false])
    }

    private func disconnect(reason: String) {
        resetSession(reason: reason)
        log("disconnect: \(reason)")
        if let p = peripheral {
            if p.state == .connected { cancelledByUs = p.identifier }   // a connected link reports its end
            central.cancelPeripheralConnection(p)
        }
        peripheral = nil
    }

    /// Ends the session (channel, keys, buffers, timers) but not the Bluetooth connection.
    private func resetSession(reason: String) {
        // Link statistics: every session's transport, length and end reason (Link › Link log).
        if let since = sessionSince {
            log("session over \(transport) ended after \(Int(Date().timeIntervalSince(since))) s: \(reason)")
            sessionSince = nil
        }
        partialSince = nil
        refreshingCharacteristics = false
        keepalive?.cancel(); keepalive = nil
        setupWatchdog?.cancel(); setupWatchdog = nil
        l2capTimer?.cancel(); l2capTimer = nil
        upgradeItem?.cancel(); upgradeItem = nil
        if let ch = channel {
            let i: InputStream? = ch.inputStream, o: OutputStream? = ch.outputStream
            i?.close(); o?.close()
        }
        let socket = tcp
        tcp = nil
        socket?.cancel()
        queuedBytes = 0
        channel = nil
        resettingTX = false
        waitingWrite = false
        wakeChar = nil
        rxChar = nil
        txChar = nil
        voice = nil
        session = nil
        handshake = nil
        keys = nil
        reader = RecordReader()
        outBuffer = Data()
        audioBacklog = 0
        transport = "none"
        settingUp = false
    }

    /// Sessions restarted in a row on a connection that stayed up (reset when a session comes up).
    private var restartsOnOpenConnection = 0

    private func failAndRetry(_ reason: String) {
        delegate?.link(self, didFail: reason)
        if networkMode {
            // A working session promotes its host to slot zero. Reuse it once on wake.
            // Failed connection attempts still advance through the fallback addresses.
            let hadSession = session != nil && state.isConnected
            disconnect(reason: reason)
            state = .searching
            if !hosts.isEmpty { index = hadSession ? 0 : (index + 1) % hosts.count }
            #if os(iOS)
            discovery?.browse(true)
            let pending = nextRoutes
            nextRoutes = nil
            if let nextRoutes = pending, nextRoutes != hosts {
                hosts = nextRoutes
                index = 0
                scheduleRetry(after: 0.1)
                return
            }
            #endif
            scheduleRetry(after: hadSession ? 0.1 : (index == 0 ? 1 : 0.15))
            return
        }
        // The session ended but the Bluetooth connection is still up (the Android phone closed the channel, a stalled
        // stream, a protocol error): start a new session on it. Cancelling and connecting again does not work then:
        // iOS does not complete a new connect while an LE link to the Android phone still exists, and that link
        // stays up for tens of seconds (seen 2026-11-22: relinks of 15 s to over a minute). Twice in a row at most.
        if let p = peripheral, p.state == .connected, restartsOnOpenConnection < 2, pairing == nil,
           !reason.hasPrefix("setup timed out"), central.state == .poweredOn {
            restartsOnOpenConnection += 1
            resetSession(reason: reason)
            log("restarting the session on the open connection (\(reason))")
            settingUp = true
            state = .connecting
            p.delegate = self
            armSetupWatchdog()
            p.discoverServices([TetherUUID.service])
            return
        }
        restartsOnOpenConnection = 0
        disconnect(reason: reason)
        reconnectSoon()
    }

    /// Over GATT after a failed L2CAP open: restart the session on this connection later to try L2CAP again, never during
    /// a call ([setCallsUp]); a busy moment waits for the next round without using up a try.
    private func scheduleL2capUpgrade() {
        guard let delay = L2capUpgrade.delay(afterTries: upgradeTries) else { return }
        upgradeItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.transport == "gatt", self.session != nil, let p = self.peripheral, p.state == .connected else { return }
            guard !self.callsUp, self.voice?.ready != true else { self.scheduleL2capUpgrade(); return }
            self.upgradeTries += 1
            let reason = "trying L2CAP again (this connection fell back to GATT after a failed L2CAP open; try \(self.upgradeTries))"
            self.resetSession(reason: reason)
            self.log("restarting the session on the open connection (\(reason))")
            self.settingUp = true
            self.state = .connecting
            p.delegate = self
            self.armSetupWatchdog()
            p.discoverServices([TetherUUID.service])
        }
        upgradeItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Recent failures, to back off when setup keeps failing instead of looping.
    private var failures: [Date] = []

    /// Re-issues the pending connect right away: a pending connect is the only thing that still works while
    /// iOS keeps the app suspended (timers do not run then, so a timer-only retry could wait minutes for the
    /// next wake-up). After repeated failures a short timer adds a pause before the next attempt.
    private func reconnectSoon() {
        if fallback.direct { armRouteTimer() }
        let now = Date()
        let step = ReconnectPolicy.next(failures: failures, now: now)
        failures = step.failures
        if case .atOnce = step.action {
            if let id = store.peripheralID, central.state == .poweredOn, isPaired,
               let p = central.retrievePeripherals(withIdentifiers: [id]).first {
                log("reconnecting at once")
                connect(p)
            }
            scheduleRetry(after: 1)   // also scans, in case the Android phone's identifier changed
        } else {
            // Backing off: no pending connect, but a scan, which iOS keeps running while we are suspended and
            // which wakes us when the Android phone advertises (a timer alone would not run until the app is opened).
            if central.state == .poweredOn, isPaired { central.scanForPeripherals(withServices: [TetherUUID.service], options: nil) }
            if case .backOff(let seconds) = step.action { scheduleRetry(after: seconds) }
        }
    }

    /// Setup (services → PSM → L2CAP → handshake) normally takes well under a second. If it stalls (seen when
    /// the iPhone reconnects while the Android phone still holds the old, dead link), drop it and start over instead of
    /// waiting for iOS's 30 s ATT timeout.
    private var setupWatchdog: DispatchWorkItem?
    private func armSetupWatchdog() {
        setupStep = "services"
        setupWatchdog?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.state.isConnected, self.peripheral?.state == .connected else { return }
            self.log("S8 v10: timeout at " + self.setupStep)
            self.directNext = !self.directAttempt
            self.failAndRetry("setup timed out")
        }
        setupWatchdog = item
        queue.asyncAfter(deadline: .now() + 12, execute: item)
    }

    /// A pairing attempt the phones refused: stop it and say so.
    private func pairingExpired() {
        pairingRejectTimer?.cancel(); pairingRejectTimer = nil
        delegate?.link(self, didFail: "Pairing code expired. Show a new one on the Android phone.")
        pairing = nil
        store.peerKey = nil
        disconnect(reason: "pairing rejected")
        central?.stopScan()
        state = .unpaired
    }

    /// After the first phone refused a pairing (perhaps another Tether phone, #88): if no phone takes the code within
    /// 15 s, the code itself was refused.
    private func armPairingRejectTimer() {
        guard pairingRejectTimer == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pairingRejectTimer = nil
            guard self.pairing != nil, self.session == nil, !self.settingUp else { return }
            self.log("no other phone took the pairing code")
            self.pairingExpired()
        }
        pairingRejectTimer = item
        queue.asyncAfter(deadline: .now() + 15, execute: item)
    }

    /// Exactly one pending retry at a time (stream end + disconnect + errors used to stack several).
    private var retryItem: DispatchWorkItem?
    private func scheduleRetry(after seconds: Double) {
        retryItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.retryItem = nil; self?.startIfReady() }
        retryItem = item
        queue.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    /// True from didConnect until the session is up or torn down: blocks a second, overlapping setup.
    private var settingUp = false
    /// Identifier of the peripheral whose connection we cancelled ourselves (its didDisconnect is expected).
    private var cancelledByUs: UUID?

    // MARK: transport

    private func openTransport(_ name: String) {
        transport = name
        reader = RecordReader()
        guard let peerKey = store.peerKey else { failAndRetry("no peer key"); return }
        let hs = CentralHandshake(staticKey: store.staticKey(), peerStatic: peerKey, token: pairing?.token)
        handshake = hs
        state = .handshaking
        setupStep = "HELLO"
        log("S8 v10: sending HELLO over " + name)
        write(hs.hello().encoded())
    }

    private func write(_ bytes: Data) {
        if let c = tcp {
            queuedBytes += bytes.count
            c.send(content: bytes, completion: .contentProcessed { [weak self,weak c] error in
                guard let self, let c, self.tcp === c else { return }
                self.queuedBytes -= bytes.count
                if error != nil { self.failAndRetry("TCP send failed") }
            })
            return
        }
        outBuffer.append(bytes)
        flush()
    }

    private func flush() {
        if let ch = channel {
            let maybeOut: OutputStream? = ch.outputStream
            guard let out = maybeOut else { return }
            while !outBuffer.isEmpty && out.hasSpaceAvailable {
                let n = outBuffer.withUnsafeBytes { out.write($0.bindMemory(to: UInt8.self).baseAddress!, maxLength: min($0.count, 2048)) }
                if n <= 0 { break }
                outBuffer.removeFirst(n)
            }
        } else if let p = peripheral, let rx = rxChar {
            guard !waitingWrite else { return }
            if directAttempt && handshake != nil && rx.properties.contains(.write) && !outBuffer.isEmpty {
                // Use acknowledged writes during setup only. Never overlap fragments.
                let n = min(20, outBuffer.count)
                waitingWrite = true
                p.writeValue(Data(outBuffer.prefix(n)), for: rx, type: .withResponse)
                outBuffer.removeFirst(n)
                return
            }
            let chunk = max(20, p.maximumWriteValueLength(for: .withoutResponse))
            while !outBuffer.isEmpty && p.canSendWriteWithoutResponse {
                let n = min(chunk, outBuffer.count)
                p.writeValue(outBuffer.prefix(n), for: rx, type: .withoutResponse)
                outBuffer.removeFirst(n)
            }
        }
        audioBacklog = outBuffer.count / 80
    }

    private func received(_ data: Data) {
        lastReceivedAt = Date()
        reader.append(data)
        do {
            while let r = try reader.next() { try handle(r) }
        } catch {
            failAndRetry("protocol error: \(error)")
            return
        }
        // A record left half received (a lost GATT chunk) never completes: the keep-alive ends such a session.
        partialSince = reader.pendingBytes == 0 ? nil : (partialSince ?? Date())
    }

    /// When the current session started (link statistics) and since when a record has been half received.
    private var sessionSince: Date?
    private var partialSince: Date?

    private func handle(_ r: Record) throws {
        if let hs = handshake, session == nil {
            if r.kind == RecordKind.reject.rawValue {
                let reason = r.body.first ?? 0
                log("rejected by peripheral: \(reason)")
                if let p = peripheral, ForeignPeripherals.verdict(reason: reason, from: p.identifier, known: store.peripheralID,
                                                                  pairing: pairing != nil, earlierPairingRejects: pairingRejects) == .stranger {
                    // Another Tether phone that does not know this iPhone (#88): leave it alone and keep looking for ours.
                    log("another Tether phone (\(p.identifier)) refused this iPhone: ignored for \(Int(ForeignPeripherals.ignoreFor / 60)) min")
                    foreign.add(p.identifier, now: Date())
                    if pairing != nil { pairingRejects += 1; armPairingRejectTimer() }
                    disconnect(reason: "rejected \(reason) by another phone")
                    state = .searching
                    startIfReady()
                    return
                }
                switch reason {
                case 3 where pairing != nil:
                    // Pairing code expired or already used: stop this pairing attempt.
                    pairingExpired()
                    return
                case 2:
                    // The Android phone does not (currently) accept this iPhone. Keep our keys – the Android phone may only be
                    // busy with a test or restoring – but back off instead of retrying every 2 s.
                    delegate?.link(self, didFail: "The Android phone does not recognise this iPhone. If you unpaired it there, pair again.")
                    disconnect(reason: "rejected 2")
                    state = .searching   // waiting to retry, not still handshaking
                    scheduleRetry(after: 60)
                    return
                case 4:
                    disconnect(reason: "peripheral busy")
                    state = .searching   // waiting to retry, not still handshaking
                    scheduleRetry(after: 5)
                    return
                default:
                    break
                }
                throw HandshakeError.rejected(reason)
            }
            setupStep = "FINISH"
            log("S8 v10: HELLO reply received")
            let (s, fin) = try hs.receive(r)
            keys = hs.keys
            session = s
            write(fin.encoded())
            return
        }
        guard let session, let keys else { return }
        if handshake != nil {
            try CentralHandshake.verifyFinish(session, keys: keys, record: r)
            handshake = nil
            disarmRouteTimer()
            directNext = !fallback.direct
            if let wake = wakeChar, !wake.isNotifying { peripheral?.setNotifyValue(true, for: wake) }
            if pairing != nil {
                pairing = nil
                pairingRejectTimer?.cancel(); pairingRejectTimer = nil
                log("paired")
            }
            if let p = peripheral { store.peripheralID = p.identifier }
            central?.stopScan()
            if networkMode {
                hosts = RoutePacket.candidates([hosts[index % hosts.count]], history: hosts)
                index = 0
                UserDefaults.standard.set(hosts, forKey: defaultsKey)
            }
            state = .connected(transport: transport)
            #if os(iOS)
            startDiscovery()
            discovery?.browse(false)
            #endif
            sessionSince = Date()
            restartsOnOpenConnection = 0
            log("session up over \(transport)")
            if transport == "l2cap" { l2capOpenFailed = false; upgradeTries = 0 } else if l2capOpenFailed { scheduleL2capUpgrade() }
            settingUp = false
            setupWatchdog?.cancel(); setupWatchdog = nil
            failures.removeAll()
            retryItem?.cancel(); retryItem = nil
            if transport == "tcp" || (transport == "gatt" && !fallback.direct) { sendNow("s8.voice", Empty()) }
            startKeepalive()
            return
        }
        let (ch, payload) = try session.open(r)
        switch ch {
        case Proto.channelControl:
            let h = try Control.header(payload)
            if h.t == "s8.offer" {
                if let offer = try? Control.body(VoiceOffer.self, from: payload) {
                    guard !fallback.direct, voice == nil, !networkMode || (!hosts.isEmpty && offer.ip == hosts[index % hosts.count]) else { return }
                    voice = LanVoice(offer, queue: queue, log: log) { [weak self] frame in
                        guard let self else { return }
                        self.delegate?.link(self, didReceiveAudio: frame)
                    }
                    voice?.calling = callsUp
                }
                return
            }
            if h.t == MsgType.ping {
                if let b = try? Control.body(PingBody.self, from: payload) { sendNow(MsgType.pong, b, re: h.id) }
            } else if h.t == MsgType.pong, let b = try? Control.body(PingBody.self, from: payload) {
                // Our own keep-alive ping came back: the link's control round trip (call statistics).
                let now = Int64(Date().timeIntervalSince1970 * 1000)
                if now >= b.ts && now - b.ts < 30_000 { lastRoundTripMs = Int(now - b.ts) }
            }
            delegate?.link(self, didReceive: h, data: payload)
        case Proto.channelAudio:
            if let f = AudioFrame.parse(payload) { delegate?.link(self, didReceiveAudio: f) }
        default:
            break
        }
    }

    /**
     * The Android phone woke this app (a call, a text, 15 min of silence, or it has no session with us). Answer at
     * once: the phone closes a session that stays silent after a wake. With no session, or a session that does not
     * answer within [WakeCheck.answerSeconds], start a new one on the open connection: a suspended app is not told
     * that the channel closed (2026-11-25: 21 minutes without a session until the app was opened).
     */
    private func wokenByPhone() {
        let now = Date()
        switch WakeCheck.onWake(hasSession: session != nil, settingUp: settingUp) {
        case .answer:
            sendNow(MsgType.ping, PingBody(ts: Int64(now.timeIntervalSince1970 * 1000)))
            let checkedSession = sessionSince
            queue.asyncAfter(deadline: .now() + WakeCheck.answerSeconds) { [weak self] in
                guard let self, self.session != nil, self.sessionSince == checkedSession else { return }
                // A suspended timer can resume before pending socket reads. Probe again.
                if self.networkMode && Date().timeIntervalSince(now) > WakeCheck.answerSeconds + 1 {
                    self.wokenByPhone()
                    return
                }
                if WakeCheck.stale(lastReceived: self.lastReceivedAt, wokenAt: now) {
                    self.log("woken by the Android phone, but the session does not answer: starting a new one")
                    self.failAndRetry("no answer after a wake")
                }
            }
        case .newSession:
            log("woken by the Android phone without a session: setting one up")
            if networkMode { startTCP(); return }
            if fallback.direct { startIfReady(); return }
            if let p = peripheral, p.state == .connected { failAndRetry("woken without a session") } else { reconnectSoon() }
        case .ignore:
            break
        }
    }

    private func startKeepalive() {
        keepalive?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 25, repeating: 25)
        // Only a ping: no client-side timeout. While suspended this timer does not run, so on wake-up
        // a receive timestamp could look stale even though the link is fine. CoreBluetooth reports real disconnects.
        t.setEventHandler { [weak self] in
            guard let self else { return }
            if let p = self.partialSince, Date().timeIntervalSince(p) > 10 { self.failAndRetry("stream stalled mid-record"); return }
            if self.networkMode && Date().timeIntervalSince(self.lastReceivedAt) > 40 {
                self.wokenByPhone()
            } else { self.sendNow(MsgType.ping, PingBody(ts: Int64(Date().timeIntervalSince1970 * 1000))) }
        }
        t.resume()
        keepalive = t
    }
}

extension TetherLink: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard !networkMode else { return }
        #if os(iOS)
        if fallback.direct && central.state != .poweredOn {
            if central.state != .unknown {
                state = .searching
                backToNetwork()
            }
            return
        }
        #endif
        switch central.state {
        case .poweredOn: startIfReady()
        case .unauthorized: state = .unauthorized
        default:
            disconnect(reason: "bluetooth \(central.state.rawValue)")
            state = .poweredOff
        }
    }

    public func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral], let p = ps.first {
            log("restored peripheral \(p.identifier) state \(p.state.rawValue)")
            peripheral = p
            p.delegate = self
            connectedThisAttempt = p.state == .connected
        }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard !networkMode, isPaired, session == nil, !settingUp else { return }
        if foreign.ignores(p.identifier, now: Date()) { return }
        if let cur = peripheral {
            if cur.state == .connected || cur.identifier == p.identifier && cur.state == .connecting { return }
            // The pending connect targets a stale identifier (Android phone Bluetooth reset / new address): switch.
            if cur.state == .connecting { central.cancelPeripheralConnection(cur) }
        }
        log("discovered \(p.identifier) rssi \(RSSI)")
        central.stopScan()
        connect(p)
    }

    public func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard !networkMode, p === peripheral else { central.cancelPeripheralConnection(p); return }
        connectWatchdog?.cancel(); connectWatchdog = nil
        connectedThisAttempt = true
        l2capOpenFailed = false; upgradeTries = 0
        log("connected \(p.identifier)")
        cancelledByUs = nil
        state = .connecting
        if settingUp { return }
        settingUp = true
        armSetupWatchdog()
        p.discoverServices([TetherUUID.service])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard !networkMode, p === peripheral else { return }
        failAndRetry("connect failed: \(Self.describe(error))")
    }

    /// CoreBluetooth error with its code (CBError 6 = connection timeout / supervision timeout, 7 = peripheral
    /// disconnected, 14 = peer removed pairing info, 15 = encryption timed out…), for the link log.
    static func describe(_ error: Error?) -> String {
        guard let e = error as NSError? else { return "-" }
        return "\(e.domain) \(e.code): \(e.localizedDescription)"
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard !networkMode else { return }
        // The disconnect we caused ourselves (failAndRetry already reconnected): not a second failure.
        if cancelledByUs == p.identifier { cancelledByUs = nil; log("disconnected (by us)"); return }
        // A connect that never connected and ends without an error was cancelled by us (opening the app, the connect
        // watchdog): not a failure. Treating it as one tore down the connect that replaced it and, after three, put
        // the app into back-off right when it should connect (seen 2026-11-22 after closing and reopening the app).
        if error == nil && !connectedThisAttempt { log("pending connect cancelled"); return }
        guard p == peripheral || peripheral == nil else { return }
        log("disconnected: \(Self.describe(error))")
        let wasDirect = fallback.direct && state.isConnected
        disconnect(reason: "peripheral disconnected")
        state = isPaired ? .searching : .unpaired
        #if os(iOS)
        if wasDirect && wifiSnapshot?.status == .satisfied && !callsUp { backToNetwork(); return }
        #endif
        reconnectSoon()
    }
}

extension TetherLink: CBPeripheralDelegate {
    /// The Android phone changed its GATT database (Tether's service restarted): if we were still setting up, look again.
    public func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard !networkMode, p === peripheral else { return }
        guard invalidatedServices.contains(where: { $0.uuid == TetherUUID.service }) else { return }
        log("Android phone services changed")
        switch ServicesChanged.action(settingUp: settingUp && channel == nil, hasSession: session != nil, transport: transport) {
        case .rediscover:
            guard p === peripheral else { return }
            resetSession(reason: "GATT handles changed during setup")
            settingUp = true
            state = .connecting
            armSetupWatchdog()
            p.discoverServices([TetherUUID.service])
        case .checkSession:
            // Another app on the Android phone may have changed its GATT services; Tether restarting there closes the
            // L2CAP channel too, but a suspended app is not told (2026-11-25: 21 minutes without a session). Ask the
            // session to answer, as after a wake, and look the characteristics up again for the wake notification.
            let now = Date()
            refreshingCharacteristics = true
            p.discoverServices([TetherUUID.service])
            sendNow(MsgType.ping, PingBody(ts: Int64(now.timeIntervalSince1970 * 1000)))
            queue.asyncAfter(deadline: .now() + WakeCheck.answerSeconds) { [weak self] in
                guard let self, self.session != nil, self.transport == "l2cap" else { return }
                if WakeCheck.stale(lastReceived: self.lastReceivedAt, wokenAt: now) {
                    self.failAndRetry("Android phone services changed")
                } else {
                    self.log("the session still answers after the services change: kept")
                }
            }
        case .restart:
            // A GATT session uses the handles that changed; Tether restarted on the Android phone (an update): new session.
            failAndRetry("Android phone services changed")
        case .ignore:
            break
        }
    }

    public func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard !networkMode, p === peripheral else { return }
        guard let s = p.services?.first(where: { $0.uuid == TetherUUID.service }) else {
            if refreshingCharacteristics { refreshingCharacteristics = false; return }   // the session check decides
            failAndRetry("service not found"); return
        }
        setupStep = "characteristics"
        p.discoverCharacteristics([TetherUUID.psm, TetherUUID.rx, TetherUUID.tx, TetherUUID.wake], for: s)
    }

    public func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard !networkMode, p === peripheral else { return }
        if refreshingCharacteristics {
            // An L2CAP session kept across a services change: new handles for the wake notification, no new setup.
            refreshingCharacteristics = false
            for c in s.characteristics ?? [] {
                switch c.uuid {
                case TetherUUID.rx: rxChar = c
                case TetherUUID.tx: txChar = c
                case TetherUUID.wake: p.setNotifyValue(true, for: c)
                default: break
                }
            }
            return
        }
        guard p === peripheral, settingUp, transport == "none", txChar == nil else { return }
        let chars = s.characteristics ?? []
        rxChar = chars.first { $0.uuid == TetherUUID.rx }
        txChar = chars.first { $0.uuid == TetherUUID.tx }
        wakeChar = chars.first { $0.uuid == TetherUUID.wake }
        guard txChar != nil, rxChar != nil else { failAndRetry("missing GATT handles"); return }
        directAttempt = directNext
        if !directAttempt, let psm = chars.first(where: { $0.uuid == TetherUUID.psm }) {
            setupStep = "PSM"
            p.readValue(for: psm)
        } else {
            startGattFallback("direct S8 setup")
        }
    }

    public func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral else { return }
        if c.uuid == TetherUUID.psm {
            guard !directAttempt, settingUp, transport == "none" else { return }
            guard error == nil, let v = c.value, v.count >= 2 else {
                // No L2CAP without the PSM, but the link does not need it: an Android phone build that still asks for
                // encryption, a broken bond left by Bluetooth tethering ("insufficient encryption key size"), or a
                // GATT connection over the classic link all still work over the GATT transport.
                startGattFallback("PSM read failed: \(error?.localizedDescription ?? "empty")")
                if channel == nil, transport == "none", txChar == nil || rxChar == nil {
                    failAndRetry("PSM read failed: \(error?.localizedDescription ?? "empty")")
                }
                return
            }
            let psm = CBL2CAPPSM(UInt16(v[v.startIndex]) | UInt16(v[v.startIndex + 1]) << 8)
            guard psm != 0 else { startGattFallback("PSM unavailable"); return }
            log("opening L2CAP psm \(psm)")
            p.openL2CAPChannel(psm)
            let fallback = DispatchWorkItem { [weak self] in self?.startGattFallback("L2CAP timeout") }
            l2capTimer = fallback
            queue.asyncAfter(deadline: .now() + 6, execute: fallback)
        } else if c === txChar, transport == "gatt", let v = c.value {
            received(v)
        } else if c.uuid == TetherUUID.wake {
            wokenByPhone()
        }
    }

    public func peripheral(_ p: CBPeripheral, didOpen ch: CBL2CAPChannel?, error: Error?) {
        if p === peripheral { l2capTimer?.cancel(); l2capTimer = nil }
        if p !== peripheral || directAttempt || !settingUp || channel != nil || transport != "none" {
            // Late or duplicate channel (e.g. GATT fallback already running): never restart a live session.
            let i: InputStream? = ch?.inputStream, o: OutputStream? = ch?.outputStream
            i?.close(); o?.close()
            return
        }
        guard let ch, error == nil else {
            startGattFallback("L2CAP open failed: \(error?.localizedDescription ?? "?")"); return
        }
        // The stream properties are optional in some SDKs; bind them through optionals.
        let maybeIn: InputStream? = ch.inputStream, maybeOut: OutputStream? = ch.outputStream
        guard let input = maybeIn, let output = maybeOut else { startGattFallback("L2CAP without streams"); return }
        channel = ch
        input.delegate = self
        output.delegate = self
        CFReadStreamSetDispatchQueue(input as CFReadStream, queue)
        CFWriteStreamSetDispatchQueue(output as CFWriteStream, queue)
        input.open()
        output.open()
        openTransport("l2cap")
    }

    private func startGattFallback(_ why: String) {
        guard channel == nil, transport == "none", let p = peripheral, let tx = txChar, rxChar != nil else { return }
        log("GATT fallback: \(why)")
        if L2capUpgrade.worthRetrying(why) { l2capOpenFailed = true }
        resettingTX = directAttempt && tx.isNotifying
        setupStep = resettingTX ? "TX reset" : "TX subscribe"
        log("S8 v10: " + setupStep)
        p.setNotifyValue(!resettingTX, for: tx)
    }

    public func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral, c === txChar, settingUp, channel == nil, transport == "none" else { return }
        if let error {
            directNext = !directAttempt
            failAndRetry("TX subscription: " + error.localizedDescription)
            return
        }
        if resettingTX && !c.isNotifying {
            resettingTX = false
            setupStep = "TX subscribe"
            p.setNotifyValue(true, for: c)
        } else if c.isNotifying && !resettingTX { openTransport("gatt") }
    }

    public func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral, c === rxChar, waitingWrite else { return }
        waitingWrite = false
        if let error {
            directNext = false
            failAndRetry("RX write: " + error.localizedDescription)
            return
        }
        if outBuffer.isEmpty && handshake != nil { log("S8 v10: acknowledged " + setupStep) }
        flush()
    }

    public func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) { flush() }
}

extension TetherLink: StreamDelegate {
    public func stream(_ s: Stream, handle event: Stream.Event) {
        guard let current = channel, s === (current.inputStream as Stream?) || s === (current.outputStream as Stream?) else { return }
        switch event {
        case .hasBytesAvailable:
            guard let input = s as? InputStream else { return }
            var buf = [UInt8](repeating: 0, count: 4096)
            while input.hasBytesAvailable {
                let n = input.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                received(Data(buf[0..<n]))
            }
        case .hasSpaceAvailable:
            flush()
        case .errorOccurred, .endEncountered:
            // Only the current channel's streams count (both of them report the end; a closed channel's late events
            // must not end the session that replaced it).
            guard let ch = channel, s === (ch.inputStream as Stream?) || s === (ch.outputStream as Stream?) else { return }
            failAndRetry("L2CAP stream ended")
        default:
            break
        }
    }
}

#endif
