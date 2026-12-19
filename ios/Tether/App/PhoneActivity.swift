import ActivityKit
import Foundation
import WidgetKit

struct PhoneSnapshot: Codable, Equatable {
    var checked: Date
    var online: Bool
    var power: Int?
    var charging: Bool
    var one: Int?
    var two: Int?
    var missed: Int
    var unread: Int
    static var group: String { Bundle.main.object(forInfoDictionaryKey:"PhoneGroup") as? String ?? "" }
    static var shared: UserDefaults? {
        guard !group.isEmpty, FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return nil }
        return UserDefaults(suiteName:group)
    }
    static var current: Self? {
        guard let data = shared?.data(forKey:"summary") else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    #if !PHONE_WIDGET
    @MainActor static func update(_ m: AppModel) {
        guard let defaults = shared else { return }
        guard m.isPaired else {
            defaults.removeObject(forKey:"summary")
            WidgetCenter.shared.reloadTimelines(ofKind:"PhoneSummary")
            return
        }
        let status = m.liveStatus
        let now = Date()
        let value = Self(checked:now,online:m.linkState.isConnected,power:status?.battery,charging:status?.charging == true,
                         one:status?.sims.first { $0.slot == 0 }?.signal, two:status?.sims.first { $0.slot == 1 }?.signal,
                         missed:m.missedCount,unread:m.unreadTotal)
        if var previous = current {
            let age = now.timeIntervalSince(previous.checked)
            previous.checked = now
            if previous == value && age < 240 { return }
        }
        defaults.set(try? JSONEncoder().encode(value),forKey:"summary")
        WidgetCenter.shared.reloadTimelines(ofKind:"PhoneSummary")
    }
    #endif
}


@available(iOS 16.2, *)
struct PhoneActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var connected: Bool
        var battery: Int?
        var charging: Bool
        var sim1: Int?
        var sim2: Int?
        var checked: Date
    }
}

#if !PHONE_WIDGET
import UIKit
import UserNotifications

@available(iOS 16.2, *)
@MainActor
private enum PhoneDisplay {
    static var lastUpdate = Date.distantPast
    static var pending: Task<Void, Never>?

    static let center = UNUserNotificationCenter.current()
    static var lastNotice = ""
    static var noticeTask: Task<Void, Never>?

    static func clearNotice() {
        noticeTask?.cancel()
        lastNotice = ""
        center.removePendingNotificationRequests(withIdentifiers: ["s8.status"])
        center.removeDeliveredNotifications(withIdentifiers: ["s8.status"])
    }

    static func notify(_ model: AppModel, state: PhoneActivity.ContentState, reason: String) {
        let title = state.connected ? "Galaxy S8 · متصل" : "Galaxy S8 · قطع"
        let battery = state.battery.map { String($0) + "%" + (state.charging ? " ⚡" : "") } ?? "—"
        func bars(_ n: Int?) -> String { n.map { String($0) + "/4" } ?? "—" }
        let body = battery + "    SIM 1  " + bars(state.sim1) + "    SIM 2  " + bars(state.sim2)
        let key = title + body
        if key == lastNotice { return }
        noticeTask?.cancel()
        noticeTask = Task {
            let settings = await center.notificationSettings()
            guard !Task.isCancelled else { return }
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                model.displayNote = reason + " · دسترسی اعلان‌ها را فعال کن"
                return
            }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.threadIdentifier = "s8.status"
            content.sound = nil
            content.interruptionLevel = .passive
            do {
                try await center.add(UNNotificationRequest(identifier: "s8.status", content: content, trigger: nil))
                guard !Task.isCancelled else { return }
                lastNotice = key
                model.displayNote = reason + (settings.lockScreenSetting == .enabled ?
                    " · اعلان وضعیت ارسال شد" : " · نمایش اعلان روی صفحهٔ قفل را فعال کن")
            } catch { model.displayNote = error.localizedDescription }
        }
    }

    static func refresh(_ model: AppModel, heartbeat: Bool) {
        let activities = Activity<PhoneActivity>.activities
        guard model.isPaired, UserDefaults.standard.object(forKey: "s8.live") as? Bool != false else {
            model.displayNote = "نمایش وضعیت خاموش است"
            clearNotice()
            pending?.cancel()
            pending = Task {
                for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) }
            }
            return
        }
        let status = model.liveStatus
        func level(_ slot: Int) -> Int? {
            guard let sim = status?.sims.first(where: { $0.slot == slot }),
                  (0...4).contains(sim.signal) else { return nil }
            return sim.signal
        }
        let state = PhoneActivity.ContentState(connected: model.linkState.isConnected,
            battery: status.flatMap { (0...100).contains($0.battery) ? $0.battery : nil },
            charging: status?.charging == true, sim1: level(0), sim2: level(1), checked: Date())
        let content = ActivityContent(state: state, staleDate: state.checked.addingTimeInterval(300))
        let notice = UserDefaults.standard.object(forKey: "s8.notice.v23") as? Bool ?? true
        let plugin = Bundle.main.bundleURL.appendingPathComponent("PlugIns/PhoneWidget.appex/PhoneWidget")
        let present = FileManager.default.fileExists(atPath: plugin.path)
        if notice || !present {
            if !activities.isEmpty {
                pending?.cancel()
                pending = Task { for activity in activities { await activity.end(nil, dismissalPolicy: .immediate) } }
            }
            notify(model, state: state, reason: notice ? "حالت اعلان" : "افزونهٔ PhoneWidget در نصب پیدا نشد")
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            model.displayNote = "اجازهٔ Live Activities در تنظیمات آیفون خاموش است"
            return
        }
        if let activity = activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            if !lastNotice.isEmpty { clearNotice() }
            model.displayNote = "در iOS ثبت شده است. اگر کارت دیده نمی‌شود، گزینهٔ اعلان را روشن کن."
            if heartbeat && Date().timeIntervalSince(lastUpdate) < 120 { return }
            if !state.connected && !activity.content.state.connected && Date().timeIntervalSince(lastUpdate) < 60 { return }
            lastUpdate = state.checked
            pending?.cancel()
            pending = Task {
                if !Task.isCancelled { await activity.update(content) }
            }
        } else if !heartbeat && UIApplication.shared.applicationState == .active {
            do {
                _ = try Activity.request(attributes: PhoneActivity(), content: content, pushType: nil)
                clearNotice()
                model.displayNote = "Live Activity شروع شد"
                lastUpdate = state.checked
            } catch {
                model.displayNote = "Live Activity: " + error.localizedDescription
                LinkJournal.shared.add(model.displayNote)
                notify(model, state: state, reason: model.displayNote)
            }
        }
    }
}

extension AppModel {
    func refreshPhoneDisplay(heartbeat: Bool = false, force: Bool = false) {
        guard !Self.runningTests, !Self.demoMode else { return }
        PhoneSnapshot.update(self)
        if #available(iOS 16.2, *) {
            if force { PhoneDisplay.lastNotice = "" }
            PhoneDisplay.refresh(self, heartbeat: heartbeat)
        }
    }
}
#endif
