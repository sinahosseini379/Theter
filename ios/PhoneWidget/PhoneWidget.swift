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

@main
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
