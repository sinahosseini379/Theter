import Contacts
import BackgroundTasks
import Intents
import UserNotifications
import Perception
import SwiftUI
import TetherCore
import UIKit

@MainActor
enum PhoneRefresh {
    // A re-signer can rewrite bundle-prefixed identifiers in the packaged plist.
    static var id: String? {
        (Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String])?.first
    }
    static var registered = false

    static func register() {
        guard let id else { LinkJournal.shared.add("Refresh: missing permitted identifier"); return }
        guard !registered else { return }
        registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            MainActor.assumeIsolatedCompat {
                let model = AppModel.shared
                schedule(model)
                let work = Task { @MainActor in
                    var success = false
                    defer {
                        UserDefaults.standard.set(Date(), forKey: "s8.lastRefresh")
                        UserDefaults.standard.set(success, forKey: "s8.refreshOK")
                        task.setTaskCompleted(success: success)
                    }
                    guard model.isPaired, !Task.isCancelled else { return }
                    let before = model.lastPhoneReport
                    model.link.appBecameActive()
                    for i in 0..<32 {
                        guard !Task.isCancelled else { return }
                        if model.lastPhoneReport > before {
                            success = true
                            return
                        }
                        if model.linkState.isConnected && i % 8 == 0 { model.send("s8.refresh", Empty()) }
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                }
                task.expirationHandler = { work.cancel() }
            }
        }
        LinkJournal.shared.add(registered ? "Refresh registered" : "Refresh registration failed")
    }

    static func schedule(_ model: AppModel) {
        guard let id, registered else {
            model.refreshNote = id == nil ? "شناسهٔ کار پس‌زمینه در نصب موجود نیست" : "ثبت کار پس‌زمینه انجام نشد"
            return
        }
        guard model.isPaired else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
            return
        }
        switch UIApplication.shared.backgroundRefreshStatus {
        case .available: break
        case .restricted: model.refreshNote = "محدود شده"; return
        default:
            model.refreshNote = ProcessInfo.processInfo.isLowPowerModeEnabled ? "حالت کم‌مصرف روشن است" : "در تنظیمات غیرفعال است"
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
            model.refreshNote = "در صف اجرای iOS"
            let defaults = UserDefaults.standard
            if let date = defaults.object(forKey: "s8.lastRefresh") as? Date {
                let result = defaults.bool(forKey: "s8.refreshOK") ? "موفق" : "بدون پاسخ"
                model.refreshNote += " · " + date.formatted(date: .abbreviated, time: .shortened) + " " + result
            }
        } catch { model.refreshNote = error.localizedDescription }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// The app is being terminated while it still ran (swiped away from the foreground or a running background):
    /// calls stop reaching this iPhone until it is opened again, so say so.
    func applicationWillTerminate(_ application: UIApplication) {
        MainActor.assumeIsolatedCompat {
            guard AppModel.shared.link.isPaired else { return }
            let c = UNMutableNotificationContent()
            c.title = String(localized: "Calls paused")
            c.body = String(localized: "The app was closed. Open it again to keep receiving calls and messages from your Android phone.")
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "app-closed", content: c,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        }
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Create the model (and with it the CBCentralManager) right away: when iOS relaunches us in the
        // background for a Bluetooth event, state restoration needs the manager during launch.
        MainActor.assumeIsolatedCompat {
            Notifications.shared.setUp()
            _ = AppModel.shared.calls // CXProvider must exist before a call can be reported
        }
        return true
    }
}

/// Simple navigation requests (e.g. tapping an SMS notification).
@MainActor @Perceptible
final class Router {
    static let shared = Router()
    var tab: Tab = .messages
    var openThread: Int64?

    enum Tab: Hashable { case recents, contacts, keypad, messages, link }

    func open(thread: Int64) {
        tab = .messages
        openThread = thread
    }

    /// A number to call that came from outside the app, waiting for the owner's tap ("Call …?").
    var dialRequest: DialRequest?
    /// A number for the Keypad to show (the Keypad takes it and clears it).
    var keypadNumber: String?
    /// A call waiting for its SIM (Link › SIM for calls › Ask every time): the dialog of `CallSimQuestion`.
    var simRequest: DialRequest?

    struct DialRequest: Identifiable, Equatable {
        let id = UUID()
        let number: String
    }

    /// A pairing link (`tether://pair?c=…`, the Android phone's QR code opened from the Camera app) waiting for
    /// the owner's tap ("Pair with …?").
    var pairRequest: PairRequest?

    struct PairRequest: Identifiable, Equatable {
        let id = UUID()
        let code: PairingCode
    }

    /// tel: / telprompt: (as the default calling app), tether:// call links and tether://pair links. Any web page
    /// can open these, so they never dial or pair by themselves: the owner confirms.
    func open(url: URL) {
        if url.scheme?.lowercased() == "im" {
            let address = String(url.absoluteString.dropFirst(3)).removingPercentEncoding ?? ""
            if let recipient = MessageRecipient.number(address) {
                compose(to: recipient)
            } else if address.contains("@"), address.count <= 254,
                      address.range(of: #"^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil,
                      let fallback = URL(string: "sms:" + address) {
                UIApplication.shared.open(fallback)
            } else {
                tab = .messages
                AppModel.shared.lastError = String(localized: "Invalid recipient")
            }
            return
        }
        if PairingCode.isPairLink(url.absoluteString) {
            tab = .link
            // Never log the link: it holds the pairing token.
            if let code = PairingCode.parse(url.absoluteString) { pairRequest = PairRequest(code: code) }
            else { AppModel.shared.lastError = String(localized: "That pairing code is incomplete. Show a new code on the Android phone and scan it again.") }
            return
        }
        guard let n = DialLink.number(from: url) else { return }
        ask(n)
    }

    /// A tap in the Phone app's Recents, Siri or the Contacts app: an INStartCallIntent. The owner chose to call
    /// in system UI, so it dials at once when the Android phone is linked (waiting a few seconds for the link
    /// after a cold launch), and asks otherwise.
    func continueActivity(_ activity: NSUserActivity) {
        guard let n = Router.number(from: activity.interaction?.intent) else { return }
        callNow(n)
    }

    /// The number of a call intent from system UI (the first contact's handle), if it is dialable.
    nonisolated static func number(from intent: INIntent?) -> String? {
        let handle = (intent as? INStartCallIntent)?.contacts?.first?.personHandle?.value
            ?? (intent as? INStartAudioCallIntent)?.contacts?.first?.personHandle?.value
        return handle.flatMap(DialLink.dialable)
    }

    /// Half-second checks for the link before `callNow` asks instead (shortened by the unit tests).
    @PerceptionIgnored var linkWaitTries = 16

    /// Dials at once if the link comes up within a few seconds, else asks.
    func callNow(_ number: String) {
        Task { @MainActor in
            let m = AppModel.shared
            for _ in 0..<linkWaitTries where !m.linkState.isConnected { try? await Task.sleep(for: .milliseconds(500)) }
            if m.linkState.isConnected && m.callScreen == nil { m.call(number) } else { ask(number) }
        }
    }

    func ask(_ number: String) {
        tab = .keypad
        dialRequest = DialRequest(number: number)
    }

    /// A number to write to (from a bubble's phone-number menu).
    var composeTo: String?
    func compose(to number: String) {
        tab = .messages
        composeTo = number
    }
}

@main
struct TetherApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    init() {
        if !AppModel.runningTests && !PhoneRefresh.registered { PhoneRefresh.register() }
    }

    var body: some Scene {
        WindowGroup {
            // As the unit tests' host the app shows nothing: the tests drive the model, not the screens.
            if AppModel.runningTests { Color.clear } else { content }
        }
    }

    private var content: some View {
        PhoneLock { RootView() }
            .environment(\.appModel, AppModel.shared)
            .environment(\.router, Router.shared)
            .onReceive(NotificationCenter.default.publisher(for: .CNContactStoreDidChange)) { _ in
                if phase == .active { Task { await AppModel.shared.reloadLocalPeople() } }
            }
            .onOpenURL { Router.shared.open(url: $0) }
            .onContinueUserActivity("INStartCallIntent") { Router.shared.continueActivity($0) }
            .onContinueUserActivity("INStartAudioCallIntent") { Router.shared.continueActivity($0) }
            .onChangeCompat(of: phase) { p in
                AppModel.shared.appActive = p == .active
                if p == .background || p == .active { PhoneRefresh.schedule(AppModel.shared) }
                if p == .active {
                    let m = AppModel.shared
                    Task { await m.reloadLocalPeople() }
                    m.refreshPhoneDisplay()
                    m.calls.checkCallKit()
                    m.requestSync()
                    Microphone.askIfNeeded(paired: m.isPaired, foreground: true)
                    // Coming back to the app during a call opens the call screen, like the Phone app.
                    if !CallController.compactCalls, let c = m.callScreen, c.state != "ended", c.state != "ringing" {
                        m.callScreenDismissed = false
                        m.showCallScreen = true
                    }
                }
            }
    }
}

import LocalAuthentication

@MainActor
enum PhoneAccess {
    static func verify() async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error:nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"باز کردن Phone با تأیید هویت")) == true
    }
}
private struct PhoneLock<Content:View>: View {
    @Environment(\.scenePhase) private var phase
    @AppStorage("phone.lock") private var enabled = false
    @State private var unlocked = false
    @State private var checking = false
    @State private var generation = 0
    let content: () -> Content

    private func unlock() {
        guard !checking, phase == .active else { return }
        let current = generation
        checking = true
        Task { @MainActor in
            let ok = await PhoneAccess.verify()
            if generation == current { unlocked = ok }
            checking = false
        }
    }
    var body: some View {
        Group {
            if !enabled || unlocked {
                content().privacySensitive(enabled)
            } else {
                VStack(spacing:18) {
                    Image(systemName:"lock.shield.fill").font(.largeTitle).foregroundStyle(.teal)
                    Text("Phone").font(.title.bold())
                    Button("باز کردن با تأیید هویت") { unlock() }.buttonStyle(.borderedProminent).disabled(checking)
                }
            }
        }
        .background(PhonePrivacyShield(enabled: enabled))
        .onChangeCompat(of:phase) { value in
            if value == .background { generation += 1; unlocked = false }
        }
        .onChangeCompat(of:enabled) { value in unlocked = value }
    }
}


// Cover presented sheets too while iOS takes the app switcher snapshot.
private struct PhonePrivacyShield: UIViewRepresentable {
    let enabled: Bool
    final class Anchor: UIView {
        let cover = UIView()
        var enabled = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            cover.removeFromSuperview()
            guard let scene = window?.windowScene else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(hideContents), name: UIScene.willDeactivateNotification, object: scene)
            NotificationCenter.default.addObserver(self, selector: #selector(revealContents), name: UIScene.didActivateNotification, object: scene)
        }
        @objc private func hideContents() {
            guard enabled, let window else { return }
            cover.frame = window.bounds
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.backgroundColor = .systemBackground
            window.addSubview(cover)
        }
        @objc private func revealContents() { cover.removeFromSuperview() }
    }
    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ view: Anchor, context: Context) {
        view.enabled = enabled
        if !enabled { view.cover.removeFromSuperview() }
    }
}
