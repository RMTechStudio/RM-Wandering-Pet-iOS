import WidgetKit
import SwiftUI
import ActivityKit

struct PetLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetActivityAttributes.self) { context in
            lockScreenView(context: context)
                .widgetURL(URL(string: "wanderingpet://companion"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    petArt(context: context, size: 52)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.petName).font(.headline)
                        Text(context.state.moodName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(deadline: context.state.deadline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("點一下打開陪伴頁，記得在時間內把牠放到下一個地點接力。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                petArt(context: context, size: 24)
            } compactTrailing: {
                Text(timerInterval: Date()...max(context.state.deadline, Date().addingTimeInterval(1)), countsDown: true)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: 52)
            } minimal: {
                petArt(context: context, size: 24)
            }
            .widgetURL(URL(string: "wanderingpet://companion"))
        }
    }

    private func petArt(context: ActivityViewContext<PetActivityAttributes>, size: CGFloat) -> some View {
        PetArtView(
            species: PetSpecies(rawValue: context.attributes.speciesRaw) ?? .cat,
            colorVariant: context.attributes.colorVariant,
            mood: .content, size: size, animated: false)
    }

    private func countdown(deadline: Date) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("剩餘")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(timerInterval: Date()...max(deadline, Date().addingTimeInterval(1)), countsDown: true)
                .font(.headline.monospacedDigit())
        }
    }

    private func lockScreenView(context: ActivityViewContext<PetActivityAttributes>) -> some View {
        HStack(spacing: 14) {
            petArt(context: context, size: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(context.attributes.petName) 陪著你")
                    .font(.headline)
                Text("心情：\(context.state.moodName) · 開心 \(context.state.happiness)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            countdown(deadline: context.state.deadline)
        }
        .padding()
    }
}
