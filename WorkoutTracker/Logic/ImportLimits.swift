import Foundation

enum ImportLimits {
    static let backupBytes = 24 * 1024 * 1024
    static let payloadBytes = 16 * 1024 * 1024
    static let siteBytes = 14_999_999

    enum Failure: LocalizedError {
        case tooLarge
        var errorDescription: String? { "This file exceeds the import size or item limit." }
    }

    // File providers can return short reads or change size after selection.
    static func read(_ url: URL, limit: Int) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var data = Data()
        while let chunk = try file.read(upToCount: min(65_536, limit - data.count + 1)), !chunk.isEmpty {
            guard chunk.count <= limit - data.count else { throw Failure.tooLarge }
            data.append(chunk)
        }
        return data
    }

    // Bound the UTF-8 input before Codable allocates arrays, dictionaries and strings.
    // JSONDecoder remains responsible for validating the JSON grammar and field types.
    static func check(_ data: Data, bytes: Int, stringBytes: Int, containers: Int, separators: Int) throws {
        guard data.count <= bytes else { throw Failure.tooLarge }
        var depth = 0
        var remainingContainers = containers
        var remainingSeparators = separators
        var stringLength: Int?
        var escaped = false
        for byte in data {
            guard byte != 0 else { throw Failure.tooLarge }
            if let length = stringLength {
                if !escaped && byte == 34 {
                    stringLength = nil
                } else {
                    guard length < stringBytes else { throw Failure.tooLarge }
                    stringLength = length + 1
                    escaped = !escaped && byte == 92
                }
                continue
            }
            switch byte {
            case 34: stringLength = 0 // quote
            case 91, 123: // [ or {
                depth += 1
                remainingContainers -= 1
                guard depth <= 16, remainingContainers >= 0 else { throw Failure.tooLarge }
            case 93, 125: depth -= 1
            case 44: // comma
                remainingSeparators -= 1
                guard remainingSeparators >= 0 else { throw Failure.tooLarge }
            default: break
            }
        }
    }
}
