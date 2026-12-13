import ActivityKit
import Foundation

nonisolated struct GuideActivity: ActivityAttributes, Sendable {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var move: String
        var next: String
        var start: Date
        var end: Date
        var finish: Date
    }
    var title: String
}
