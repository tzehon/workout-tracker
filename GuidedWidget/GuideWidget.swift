import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GuideWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GuideActivity.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Label(context.attributes.title, systemImage: "timer").font(.caption)
                    Text(context.isStale ? "Workout remaining" : context.state.move).font(.headline)
                    if !context.isStale { Text("Next · " + context.state.next).font(.caption) }
                }
                Spacer()
                countdown(context).font(.title2.bold()).frame(width: 95)
            }.padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "figure.gymnastics") }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.isStale ? "Workout remaining" : context.state.move).font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) { countdown(context).frame(width: 68) }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? context.attributes.title : "Next · " + context.state.next)
                }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                countdown(context).frame(width: 52).font(.caption)
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }

    private func countdown(_ context: ActivityViewContext<GuideActivity>) -> some View {
        let end = context.isStale ? context.state.finish : context.state.end
        return Text(timerInterval: context.state.start...end, countsDown: true)
            .monospacedDigit().multilineTextAlignment(.trailing)
    }
}
