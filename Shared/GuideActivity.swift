import ActivityKit
import Foundation

nonisolated struct GuideActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var move: String
        var next: String
        var start: Date
        var end: Date
        var finish: Date
    }
    var title: String
}
