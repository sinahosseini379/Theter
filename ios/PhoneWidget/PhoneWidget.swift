import ActivityKit
import SwiftUI
import WidgetKit

private struct Bars: View {
    let slot: Int
    let level: Int?
    var body: some View {
        HStack(spacing: 6) {
            Text("SIM \(slot)").font(.caption.weight(.medium))
            if let level {
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1.2)
                            .fill(i < level ? Color.teal : Color.secondary.opacity(0.35))
                            .frame(width: 4, height: CGFloat(5 + i * 4))
                    }
                }
            } else { Text("—") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("SIM \(slot)")
        .accessibilityValue(level.map { "\($0) / 4" } ?? "—")
    }
}

private struct PhoneCard: View {
    let context: ActivityViewContext<PhoneActivity>
    var body: some View {
        let value = context.state
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "iphone.radiowaves.left.and.right")
                Text("Galaxy S8").font(.headline)
                Spacer()
                Circle().fill(context.isStale ? Color.orange : value.connected ? Color.teal : Color.secondary)
                    .frame(width: 8, height: 8)
                Text(context.isStale ? "نیاز به بررسی" : value.connected ? "متصل" : "قطع")
                    .font(.subheadline.bold())
            }
            HStack {
                Label(value.battery.map { "\($0)%" } ?? "—",
                      systemImage: value.charging ? "bolt.fill" : "battery.50")
                    .font(.subheadline.monospacedDigit())
                Spacer()
                Bars(slot: 1, level: value.sim1)
                Spacer()
                Bars(slot: 2, level: value.sim2)
            }.opacity(context.isStale ? 0.55 : 1)
            HStack {
                Text("آخرین بررسی")
                Text(value.checked, style: .time)
            }.font(.caption2).foregroundStyle(.secondary)
        }.padding(.horizontal, 18).padding(.vertical, 12)
    }
}

struct PhoneWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PhoneActivity.self) { context in
            PhoneCard(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { PhoneCard(context: context) }
            } compactLeading: {
                Image(systemName: context.isStale ? "clock" : context.state.connected ? "link" : "xmark")
            } compactTrailing: {
                Text(context.isStale ? "—" : context.state.battery.map { "\($0)%" } ?? "—").font(.caption)
            } minimal: {
                Image(systemName: context.isStale ? "clock" : context.state.connected ? "link" : "xmark")
            }
        }
    }
}

private struct SummaryEntry: TimelineEntry {
    let date: Date
    let snapshot: PhoneSnapshot?
}
private struct SummaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> SummaryEntry { SummaryEntry(date:Date(),snapshot:nil) }
    func getSnapshot(in context: Context, completion: @escaping (SummaryEntry)->Void) {
        completion(SummaryEntry(date:Date(),snapshot:PhoneSnapshot.current))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SummaryEntry>)->Void) {
        let now = Date()
        let snapshot = PhoneSnapshot.current
        var entries = [SummaryEntry(date:now,snapshot:snapshot)]
        if let expiry = snapshot?.checked.addingTimeInterval(301), expiry > now {
            entries.append(SummaryEntry(date:expiry,snapshot:snapshot))
        }
        completion(Timeline(entries:entries,policy:.after(now.addingTimeInterval(900))))
    }
}
private struct SummaryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SummaryEntry
    @ViewBuilder private var card: some View {
        if let s = entry.snapshot {
            let stale = entry.date.timeIntervalSince(s.checked) > 300
            VStack(alignment:.leading,spacing:family == .accessoryRectangular ? 1 : 7) {
                HStack {
                    Circle().fill(stale ? Color.orange : s.online ? .teal : .secondary).frame(width:8,height:8)
                    Text(stale ? "قدیمی" : s.online ? "متصل" : "قطع").fontWeight(.semibold)
                    Spacer()
                    Text((s.power.map { "\($0)%" } ?? "—") + (s.charging ? " ⚡" : ""))
                }
                HStack { Bars(slot:1,level:s.one); Spacer(); Bars(slot:2,level:s.two) }
                HStack {
                    Label(String(s.missed),systemImage:"phone.down.fill")
                    Label(String(s.unread),systemImage:"message.fill")
                    Spacer()
                    Text(s.checked,style:.time).foregroundStyle(.secondary)
                }.privacySensitive()
            }.font(.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        } else {
            Text(PhoneSnapshot.shared == nil ? "App Group فعال نیست" : "Phone را باز کنید").font(.caption)
        }
    }
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            card.containerBackground(for:.widget) { Color.teal.opacity(0.09) }
        } else { card }
    }
}
struct PhoneSummary: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"PhoneSummary",provider:SummaryProvider()) { SummaryView(entry:$0) }
            .configurationDisplayName("Phone · Galaxy S8")
            .description("باتری، آنتن، تماس‌های از دست رفته و پیام‌های خوانده‌نشده")
            .supportedFamilies([.systemSmall,.systemMedium,.accessoryRectangular])
    }
}
@main
struct PhoneWidgets: WidgetBundle {
    var body: some Widget { PhoneSummary(); PhoneWidget() }
}
