import Foundation

enum AudioTrackMatching {
    // Match server stream indices to the actual media options exposed by AVFoundation.
    static func mapping(server: [(Int, String?)], options: [String?]) -> [Int: Int]? {
        guard server.count == options.count else { return nil }
        func language(_ value: String?) -> String? {
            guard let value, !value.isEmpty, value != "und" else { return nil }
            return Locale(identifier: value).language.languageCode?.identifier
        }
        let source = server.map { language($0.1) }
        let native = options.map(language)
        if zip(source, native).allSatisfy({ $0 == nil || $1 == nil || $0 == $1 }) {
            return Dictionary(uniqueKeysWithValues: server.enumerated().map { ($0.element.0, $0.offset) })
        }
        var available = Array(options.indices)
        var result: [Int: Int] = [:]
        for (index, code) in zip(server.map(\.0), source) {
            guard let code, let match = available.firstIndex(where: { native[$0] == code }) else { return nil }
            result[index] = available.remove(at: match)
        }
        return result
    }
}
