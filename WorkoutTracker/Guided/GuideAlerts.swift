import ActivityKit
import Foundation
import UserNotifications

/// iOS may suspend the app. Schedule upcoming transitions locally in advance.
/// When the displayed interval expires the activity falls back to the workout clock.
enum GuideAlerts {
    static let identifiers = (0..<60).map { "rings.interval.\($0)" }
    private static var queue: Task<Void, Never>?

    private static var liveTask: Task<Void, Never>?

    // Keep the non-Sendable Activity handles on the same executor as their
    // asynchronous SDK calls. Only the immutable timer snapshot crosses over.
    @concurrent
    private nonisolated static func publish(_ state: GuideActivity.ContentState?, title: String) async {
        let activities = Activity<GuideActivity>.activities
        guard let state else {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.end)
        if let activity = activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            await activity.update(content)
        } else {
            _ = try? Activity.request(attributes: GuideActivity(title: title), content: content, pushType: nil)
        }
    }

    private static func enqueue(_ state: GuideActivity.ContentState?, title: String = "") {
        let previous = liveTask
        liveTask = Task {
            await previous?.value
            await publish(state, title: title)
        }
    }

    static func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func stop() {
        queue?.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        enqueue(nil)
    }

    static func sync(_ run: GuidedRun, preferences: GuidePreferences) {
        guard run.began != nil, let item = run.current else { stop(); return }
        guard !GuideCache.testing else { return }
        let now = Date.now
        let first = max(0.1, run.timeLeft(now))
        let future = run.intervals.dropFirst(run.index + 1)
        let catalog = GuideCatalog.shared
        let nextName = future.first.map { catalog.move($0.move)?.name ?? "Rest" } ?? "Review workout"
        let finish = now.addingTimeInterval(first + Double(future.reduce(0) { $0 + $1.step.seconds }))
        if preferences.live && ActivityAuthorizationInfo().areActivitiesEnabled {
            let end = now.addingTimeInterval(first)
            let state = GuideActivity.ContentState(move: catalog.move(item.move)?.name ?? "Rest", next: nextName,
                                                   start: now, end: end, finish: finish)
            enqueue(state, title: run.title)
        }
        queue?.cancel()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard preferences.reminders else { return }
        queue = Task {
            var time = now.addingTimeInterval(first)
            for (index, key) in identifiers.enumerated() {
                if Task.isCancelled { return }
                let slot = run.index + 1 + index
                let next = slot < run.intervals.count ? run.intervals[slot] : nil
                let message = UNMutableNotificationContent()
                message.title = run.title
                if let next {
                    message.body = (catalog.move(next.move)?.name ?? "Rest") + " · " + GuideCache.time(next.step.seconds)
                } else { message.body = "Review and save your workout." }
                if preferences.sound { message.sound = .default }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, time.timeIntervalSinceNow), repeats: false)
                try? await center.add(UNNotificationRequest(identifier: key, content: message, trigger: trigger))
                guard let next else { return }
                time.addTimeInterval(Double(next.step.seconds))
            }
        }
    }
}
