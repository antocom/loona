import Foundation

struct MediaChapter: Equatable, Identifiable {
    let start: Double
    let end: Double
    let name: String
    let markerType: String
    var id: Int { Int((start * 1000).rounded()) }
    var kind: ChapterKind { SmartPlayback.kind(name: name, markerType: markerType) }
    var duration: Double { end - start }
}

enum ChapterKind {
    case intro, recap, credits, chapter
}

struct ChapterAction {
    let chapter: MediaChapter
    let target: Double
    let label: String
    let canAutoSkip: Bool
}

enum SmartPlayback {
    static func kind(name: String, markerType: String = "") -> ChapterKind {
        let marker = markerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if marker == "intro" { return .intro }
        if marker == "recap" { return .recap }
        if marker == "credits" || marker == "outro" { return .credits }
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return .chapter }
        func matches(_ pattern: String) -> Bool {
            value.range(of: pattern, options: .regularExpression) != nil
        }
        if matches(#"\b(recap|riepilogo|riassunto|previously|anteprima)\b"#) { return .recap }
        if matches(#"\b(intro|opening|sigla|tema|theme|titoli di testa)\b"#) { return .intro }
        if matches(#"\b(credits|outro|ending|closing|titoli di coda)\b"#) { return .credits }
        return .chapter
    }

    static func parseChapters(_ raw: [[String: Any]], duration: Double) -> [MediaChapter] {
        let rows: [(Double, String, String)] = raw.compactMap { entry in
            let ticks = (entry["StartPositionTicks"] as? NSNumber)?.doubleValue ?? 0
            let start = ticks / 10_000_000
            let name = entry["Name"] as? String ?? ""
            let marker = entry["MarkerType"] as? String ?? ""
            return (start, name, marker)
        }.sorted { $0.0 < $1.0 }
        var result: [MediaChapter] = []
        for (index, row) in rows.enumerated() {
            let end: Double
            if index + 1 < rows.count {
                end = rows[index + 1].0
            } else if duration > row.0 {
                end = duration
            } else {
                end = row.0
            }
            guard end > row.0 else { continue }
            result.append(MediaChapter(start: row.0, end: end, name: row.1, markerType: row.2))
        }
        return result
    }

    static func chapterAction(at time: Double, chapters: [MediaChapter], autoSkip: Bool = true) -> ChapterAction? {
        guard let chapter = chapters.first(where: { time >= $0.start && time < $0.end }),
              chapter.end > chapter.start else { return nil }
        let kind = chapter.kind
        guard kind != .chapter else { return nil }
        guard chapter.end - time > 1 else { return nil }
        if kind == .credits {
            if let later = chapters.filter({ $0.start > chapter.start }).sorted(by: { $0.start < $1.start }).first {
                return ChapterAction(chapter: chapter, target: later.start,
                                     label: "Vai alla scena dopo i titoli", canAutoSkip: false)
            }
            return ChapterAction(chapter: chapter, target: chapter.end,
                                 label: "Salta titoli di coda", canAutoSkip: autoSkip)
        }
        guard chapter.duration <= 360 else { return nil }
        return ChapterAction(chapter: chapter, target: chapter.end,
                             label: kind == .intro ? "Salta sigla" : "Salta riepilogo",
                             canAutoSkip: autoSkip)
    }

    /// Rewinds a resume point to the start of the current or previous subtitle
    /// cue, or five seconds when no cue is available.
    static func resumeTarget(_ resume: Double, cues: [SubtitleCue]) -> (seconds: Double, fromCue: Bool) {
        guard resume > 0 else { return (0, false) }
        for cue in cues where cue.start <= resume && resume <= cue.end + 0.5 {
            if resume - cue.start <= 30 {
                return (max(0, cue.start), true)
            }
            break
        }
        for cue in cues.reversed() where cue.start <= resume && resume - cue.start <= 30 {
            return (max(0, cue.start), true)
        }
        if resume <= 20 { return (resume, false) }
        return (max(0, resume - 5), false)
    }

    static func seriesMemoryKey(seriesID: String?, seriesName: String?) -> String? {
        if let id = seriesID?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return "trackMemory.series.\(id)"
        }
        if let name = seriesName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !name.isEmpty {
            return "trackMemory.series.name.\(name)"
        }
        return nil
    }

    static func rememberedLanguage(seriesKey: String, field: String) -> String? {
        UserDefaults.standard.string(forKey: "\(seriesKey).\(field)")
    }

    static func rememberLanguage(seriesKey: String?, field: String, language: String?) {
        guard let seriesKey, let language, !language.isEmpty else { return }
        UserDefaults.standard.set(language, forKey: "\(seriesKey).\(field)")
    }

    static func languageMatches(preferred: String, available: String) -> Bool {
        let iso = ["ar": "ara", "de": "deu", "en": "eng", "es": "spa", "fr": "fra",
                   "it": "ita", "ja": "jpn", "ko": "kor", "nl": "nld", "pt": "por",
                   "ru": "rus", "zh": "zho"]
        func code(_ value: String) -> String {
            let base = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                .replacingOccurrences(of: "_", with: "-").split(separator: "-").first.map(String.init) ?? ""
            return iso[base] ?? base
        }
        let wanted = code(preferred), actual = code(available)
        return !wanted.isEmpty && wanted == actual
    }
}
