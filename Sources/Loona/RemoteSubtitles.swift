import Foundation

struct RemoteSubtitle: Decodable, Identifiable {
    let Id: String
    let Name: String?
    let ProviderName: String?
    let Language: String?
    let IsHashMatch: Bool?
    let IsForced: Bool?
    let IsHearingImpaired: Bool?
    var id: String { Id }
    var title: String { Name ?? Language ?? "Sottotitolo" }
}

struct SubtitleCue: Equatable {
    let start: Double
    let end: Double
    let text: String
}

enum SubtitleTiming {
    static let limit = 10_000
    static func clamp(_ milliseconds: Int) -> Int { min(limit, max(-limit, milliseconds)) }
    static func sourceTime(videoTime: Double, delay: Int) -> Double {
        videoTime - Double(clamp(delay)) / 1000
    }

    static func cue(at time: Double, in cues: [SubtitleCue]) -> SubtitleCue? {
        var lower = 0, upper = cues.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if cues[middle].start <= time { lower = middle + 1 } else { upper = middle }
        }
        guard lower > 0 else { return nil }
        return cues[lower - 1].end > time ? cues[lower - 1] : nil
    }
}

enum WebVTT {
    /// Decodes subtitle bytes. UTF-8 is the usual case; Latin-1 and UTF-16
    /// files are accepted too, and text decoded twice ("Ã¨" instead of "è")
    /// is repaired.
    static func text(from data: Data) -> String? {
        var value: String?
        if data.count >= 2, data[data.startIndex] == 0xFE, data[data.startIndex + 1] == 0xFF {
            value = String(data: data.dropFirst(2), encoding: .utf16BigEndian)
        } else if data.count >= 2, data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xFE {
            value = String(data: data.dropFirst(2), encoding: .utf16LittleEndian)
        } else if let utf8 = String(data: data, encoding: .utf8) {
            value = utf8
        } else if let cp1252 = String(data: data, encoding: .windowsCP1252) {
            value = cp1252
        } else {
            value = String(data: data, encoding: .isoLatin1)
        }
        guard var text = value else { return nil }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        for _ in 0..<3 {
            guard text.contains("Ã") || text.contains("Â") || text.contains("â€"),
                  let bytes = text.data(using: .isoLatin1),
                  let fixed = String(data: bytes, encoding: .utf8), fixed != text else { break }
            text = fixed
        }
        return text
    }

    static func cues(from data: Data) -> [SubtitleCue] {
        guard let input = text(from: data) else { return [] }
        let normalized = input.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        func seconds(_ value: String) -> Double? {
            let parts = value.replacingOccurrences(of: ",", with: ".").split(separator: ":")
            guard (2...3).contains(parts.count), let last = Double(parts.last!) else { return nil }
            let minutes = Double(parts[parts.count - 2]) ?? 0
            let hours = parts.count == 3 ? (Double(parts[0]) ?? 0) : 0
            return hours * 3600 + minutes * 60 + last
        }
        return normalized.components(separatedBy: "\n\n").compactMap { block in
            let lines = block.components(separatedBy: "\n")
            guard let index = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let times = lines[index].components(separatedBy: "-->")
            guard times.count == 2,
                  let start = seconds(times[0].trimmingCharacters(in: .whitespaces)),
                  let endString = times[1].split(whereSeparator: { $0.isWhitespace }).first,
                  let end = seconds(String(endString)), end > start else { return nil }
            let text = lines.dropFirst(index + 1).joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&nbsp;", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : SubtitleCue(start: start, end: end, text: text)
        }.sorted { $0.start < $1.start }
    }
}

struct SubtitleLanguage: Identifiable {
    let code: String
    let name: String
    var id: String { code }
}

let subtitleLanguages: [SubtitleLanguage] = [
    .init(code: "ita", name: "Italiano"), .init(code: "eng", name: "Inglese"),
    .init(code: "fra", name: "Francese"), .init(code: "deu", name: "Tedesco"),
    .init(code: "spa", name: "Spagnolo"), .init(code: "por", name: "Portoghese"),
    .init(code: "jpn", name: "Giapponese"), .init(code: "kor", name: "Coreano"),
    .init(code: "zho", name: "Cinese"), .init(code: "ara", name: "Arabo")
]
