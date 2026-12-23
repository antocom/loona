import Foundation
import SQLite3
import SwiftUI
import AppKit

struct IMDbTitle: Identifiable, Hashable {
    let id: String
    let title: String
    let year: String
    let type: String
    let rating: String
    let votes: String
    var link: URL { URL(string: "https://www.imdb.com/title/\(id)/")! }
}

struct IMDbPerson: Identifiable, Hashable {
    let id: String
    let name: String
    let role: String
    var link: URL { URL(string: "https://www.imdb.com/name/\(id)/")! }
}

private enum IMDbDatabaseError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private final class IMDbDatabase {
    var handle: OpaquePointer?
    init(_ url: URL, readOnly: Bool) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK else {
            if let handle { sqlite3_close(handle) }
            handle = nil
            throw IMDbDatabaseError.message("Impossibile aprire il catalogo IMDb.")
        }
    }
    deinit { sqlite3_close(handle) }
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
            throw IMDbDatabaseError.message(String(cString: sqlite3_errmsg(handle)))
        }
    }
    func statement(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw IMDbDatabaseError.message(String(cString: sqlite3_errmsg(handle)))
        }
        return stmt
    }
    func rows(_ sql: String, _ args: [String]) -> [[String]] {
        guard let stmt = try? statement(sql) else { return [] }
        defer { sqlite3_finalize(stmt) }
        for (i, arg) in args.enumerated() { sqlite3_bind_text(stmt, Int32(i + 1), arg, -1, sqliteTransient) }
        var result: [[String]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            result.append((0..<sqlite3_column_count(stmt)).map { col in
                guard let text = sqlite3_column_text(stmt, col) else { return "" }
                return String(cString: text)
            })
        }
        return result
    }
}

private enum IMDbImporter {
    static let files = ["title.basics", "title.ratings", "title.crew", "title.principals", "name.basics"]

    static func run(folder: URL, destination: URL, progress: @escaping (String) -> Void) throws {
        let paths = try files.map { name -> URL in
            let plain = folder.appendingPathComponent(name + ".tsv")
            let compressed = folder.appendingPathComponent(name + ".tsv.gz")
            if FileManager.default.fileExists(atPath: plain.path) { return plain }
            if FileManager.default.fileExists(atPath: compressed.path) { return compressed }
            throw IMDbDatabaseError.message("Manca il file \(name).tsv oppure \(name).tsv.gz.")
        }
        let db = try IMDbDatabase(destination, readOnly: false)
        try db.execute("""
            PRAGMA journal_mode=OFF;
            CREATE TABLE titles(id TEXT PRIMARY KEY, type TEXT, title TEXT, original TEXT, year TEXT, genres TEXT);
            CREATE TABLE ratings(id TEXT PRIMARY KEY, rating TEXT, votes TEXT);
            CREATE TABLE directors(titleID TEXT, personID TEXT);
            CREATE TABLE principals(titleID TEXT, personID TEXT, role TEXT);
            CREATE TABLE names(id TEXT PRIMARY KEY, name TEXT);
            BEGIN;
            """)
        let inserts = [
            "INSERT INTO titles VALUES(?,?,?,?,?,?)",
            "INSERT INTO ratings VALUES(?,?,?)",
            "INSERT INTO directors VALUES(?,?)",
            "INSERT INTO principals VALUES(?,?,?)",
            "INSERT INTO names VALUES(?,?)"
        ]
        for (kind, path) in paths.enumerated() {
            progress("Importazione di \(files[kind])…")
            let stmt = try db.statement(inserts[kind])
            defer { sqlite3_finalize(stmt) }
            try readLines(path) { fields in
                var values: [[String]] = []
                switch kind {
                case 0:
                    guard fields.count >= 9, ["movie", "tvSeries", "tvMiniSeries", "tvEpisode", "short"].contains(fields[1]) else { return }
                    values = [[fields[0], fields[1], fields[2], fields[3], fields[5], fields[8]]]
                case 1:
                    guard fields.count >= 3 else { return }
                    values = [[fields[0], fields[1], fields[2]]]
                case 2:
                    guard fields.count >= 3, fields[1] != "\\N" else { return }
                    values = fields[1].split(separator: ",").map { [fields[0], String($0)] }
                case 3:
                    guard fields.count >= 4, ["actor", "actress", "director"].contains(fields[3]) else { return }
                    values = [[fields[0], fields[2], fields[3]]]
                default:
                    guard fields.count >= 2 else { return }
                    values = [[fields[0], fields[1]]]
                }
                for row in values {
                    sqlite3_reset(stmt)
                    sqlite3_clear_bindings(stmt)
                    for (i, value) in row.enumerated() {
                        sqlite3_bind_text(stmt, Int32(i + 1), value, -1, sqliteTransient)
                    }
                    guard sqlite3_step(stmt) == SQLITE_DONE else {
                        throw IMDbDatabaseError.message(String(cString: sqlite3_errmsg(db.handle)))
                    }
                }
            }
        }
        try db.execute("""
            COMMIT;
            CREATE INDEX titles_name ON titles(title COLLATE NOCASE, year);
            CREATE INDEX titles_original ON titles(original COLLATE NOCASE, year);
            CREATE INDEX directors_title ON directors(titleID);
            CREATE INDEX directors_person ON directors(personID);
            CREATE INDEX principals_title ON principals(titleID);
            CREATE INDEX principals_person ON principals(personID);
            """)
    }

    private static func readLines(_ url: URL, consume: ([String]) throws -> Void) throws {
        var process: Process?
        let input: FileHandle
        if url.pathExtension == "gz" {
            let pipe = Pipe()
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
            task.arguments = ["-dc", url.path]
            task.standardOutput = pipe
            task.standardError = FileHandle.nullDevice
            try task.run()
            process = task
            input = pipe.fileHandleForReading
        } else {
            input = try FileHandle(forReadingFrom: url)
        }
        defer {
            try? input.close()
            if let process, process.isRunning { process.terminate() }
        }
        var tail = Data()
        var header = true
        func line(_ data: Data.SubSequence) throws {
            if header { header = false; return }
            if !data.isEmpty, let text = String(data: Data(data), encoding: .utf8) {
                try consume(text.trimmingCharacters(in: .newlines).components(separatedBy: "\t"))
            }
        }
        while let chunk = try input.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            tail.append(chunk)
            let parts = tail.split(separator: 10, omittingEmptySubsequences: false)
            if let last = parts.last {
                for part in parts.dropLast() { try line(part) }
                tail = Data(last)
            }
        }
        if !tail.isEmpty { try line(tail[...]) }
        if let process {
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw IMDbDatabaseError.message("Impossibile leggere il file compresso.")
            }
        }
    }
}

@MainActor
final class IMDbLibrary: ObservableObject {
    static let shared = IMDbLibrary()
    @Published private(set) var importing = false
    @Published private(set) var status = ""
    @Published private(set) var revision = UUID()
    private let databaseURL: URL
    var available: Bool { FileManager.default.fileExists(atPath: databaseURL.path) }

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Loona", isDirectory: true)
        databaseURL = dir.appendingPathComponent("imdb-personal.sqlite")
    }

    func importFolder(_ folder: URL) {
        guard !importing else { return }
        importing = true
        status = "Preparazione…"
        let destination = databaseURL
        Task {
            do {
                try await Task.detached {
                    let fm = FileManager.default
                    try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let temporary = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".sqlite")
                    defer { try? fm.removeItem(at: temporary) }
                    try IMDbImporter.run(folder: folder, destination: temporary) { message in
                        Task { @MainActor in IMDbLibrary.shared.status = message }
                    }
                    if fm.fileExists(atPath: destination.path) {
                        _ = try fm.replaceItemAt(destination, withItemAt: temporary)
                    } else {
                        try fm.moveItem(at: temporary, to: destination)
                    }
                }.value
                revision = UUID()
                status = "Catalogo IMDb importato."
            } catch {
                status = error.localizedDescription
            }
            importing = false
        }
    }

    private func database() -> IMDbDatabase? { try? IMDbDatabase(databaseURL, readOnly: true) }

    func title(id: String?, name: String, year: Int?) -> IMDbTitle? {
        guard let db = database() else { return nil }
        let columns = "t.id,t.title,t.year,t.type,coalesce(r.rating,''),coalesce(r.votes,'')"
        let rows: [[String]]
        if let id, id.hasPrefix("tt") {
            rows = db.rows("SELECT \(columns) FROM titles t LEFT JOIN ratings r ON r.id=t.id WHERE t.id=?", [id])
        } else {
            guard let year else { return nil }
            rows = db.rows("SELECT \(columns) FROM titles t LEFT JOIN ratings r ON r.id=t.id WHERE (t.title=? COLLATE NOCASE OR t.original=? COLLATE NOCASE) AND t.year=? LIMIT 2", [name, name, String(year)])
        }
        return rows.count == 1 ? Self.titleRow(rows[0]) : nil
    }

    private static func titleRow(_ row: [String]) -> IMDbTitle {
        IMDbTitle(id: row[0], title: row[1], year: row[2], type: row[3], rating: row[4], votes: row[5])
    }

    func cast(_ titleID: String) -> [IMDbPerson] {
        database()?.rows("""
            SELECT n.id,n.name,p.role FROM principals p JOIN names n ON n.id=p.personID
            WHERE p.titleID=? ORDER BY CASE p.role WHEN 'actor' THEN 0 WHEN 'actress' THEN 0 ELSE 1 END
            """, [titleID]).map { IMDbPerson(id: $0[0], name: $0[1], role: $0[2]) } ?? []
    }

    func filmography(_ personID: String) -> [IMDbTitle] {
        database()?.rows("""
            SELECT DISTINCT t.id,t.title,t.year,t.type,coalesce(r.rating,''),coalesce(r.votes,'')
            FROM titles t LEFT JOIN ratings r ON r.id=t.id
            WHERE t.id IN (SELECT titleID FROM principals WHERE personID=? UNION SELECT titleID FROM directors WHERE personID=?)
            AND t.type IN ('movie','tvSeries','tvMiniSeries') ORDER BY t.year DESC
            """, [personID, personID]).map(Self.titleRow) ?? []
    }

    func sameDirector(_ titleID: String) -> [IMDbTitle] {
        database()?.rows("""
            SELECT DISTINCT t.id,t.title,t.year,t.type,coalesce(r.rating,''),coalesce(r.votes,'')
            FROM titles t LEFT JOIN ratings r ON r.id=t.id
            WHERE t.type='movie' AND t.id<>? AND t.id IN (
                SELECT d.titleID FROM directors d WHERE d.personID IN (SELECT personID FROM directors WHERE titleID=?))
            ORDER BY CAST(r.votes AS INTEGER) DESC
            """, [titleID, titleID]).map(Self.titleRow) ?? []
    }

    func similarByGenre(_ titleID: String) -> [IMDbTitle] {
        guard let db = database(),
              let title = db.rows("SELECT genres,type FROM titles WHERE id=?", [titleID]).first,
              let genres = title.first,
              let genre = genres.split(separator: ",").first, genre != "\\N" else { return [] }
        let isSeries = ["tvSeries", "tvMiniSeries"].contains(title[1])
        let types = isSeries ? "'tvSeries','tvMiniSeries'" : "'movie'"
        return db.rows("""
            SELECT t.id,t.title,t.year,t.type,coalesce(r.rating,''),coalesce(r.votes,'')
            FROM titles t JOIN ratings r ON r.id=t.id
            WHERE t.type IN (\(types)) AND t.id<>? AND (','||t.genres||',') LIKE ?
            ORDER BY CAST(r.votes AS INTEGER) DESC LIMIT 12
            """, [titleID, "%,\(genre),%"]).map(Self.titleRow)
    }
}

struct DataSourcesPreferences: View {
    let chooseFolder: () -> Void
    @ObservedObject private var imdb = IMDbLibrary.shared
    @AppStorage("tmdbAPIKey") private var tmdbKey = ""
    @AppStorage("radarrBaseURL") private var radarrAddress = ""
    @AppStorage("radarrRootFolder") private var radarrRootFolder = ""
    @AppStorage("radarrQualityProfileID") private var radarrProfileRaw = ""
    @State private var tmdbStatus = ""
    @State private var checkingTMDB = false
    @State private var radarrAPIKey = ""
    @State private var radarrFolders: [RadarrRootFolder] = []
    @State private var radarrProfiles: [RadarrQualityProfile] = []
    @State private var radarrStatus = ""
    @State private var checkingRadarr = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Fonti dei dati").font(.system(size: 24, weight: .bold)).foregroundStyle(LoonaStyle.text)
            VStack(alignment: .leading, spacing: 9) {
                Text("The Movie Database · TMDB").font(.headline).foregroundStyle(LoonaStyle.text)
                Text("Per esplorare film, registi e filmografie anche fuori dalla libreria, inserisci la chiave API v3 di TMDB.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                SecureField("Chiave API v3", text: $tmdbKey).textFieldStyle(.roundedBorder)
                    .onChange(of: tmdbKey) { _ in tmdbStatus = ""; SharedSettings.shared.publish() }
                HStack {
                    InlineLink("Richiedi una chiave", destination: URL(string: "https://www.themoviedb.org/settings/api")!)
                    Button("Verifica collegamento") {
                        let key = tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        checkingTMDB = true
                        Task {
                            defer { checkingTMDB = false }
                            do {
                                try await TMDBCatalog.validate(key: key)
                                tmdbStatus = "Collegamento riuscito."
                            } catch {
                                tmdbStatus = "Collegamento non riuscito. Controlla la chiave e la connessione."
                            }
                        }
                    }.disabled(tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || checkingTMDB)
                }
                if checkingTMDB { ProgressView().controlSize(.small) }
                if !tmdbStatus.isEmpty { Text(tmdbStatus).font(.caption).foregroundStyle(LoonaStyle.muted) }
                Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                    .font(.caption2).foregroundStyle(LoonaStyle.muted)
            }
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text("Radarr").font(.headline).foregroundStyle(LoonaStyle.text)
                Text("Collega Radarr per aggiungere i film suggeriti che non sono nella libreria Emby.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                TextField("Indirizzo Radarr", text: $radarrAddress).textFieldStyle(.roundedBorder)
                SecureField("Chiave API", text: $radarrAPIKey).textFieldStyle(.roundedBorder)
                HStack {
                    Button(checkingRadarr ? "Verifica…" : "Verifica e carica opzioni") {
                        checkingRadarr = true
                        Task {
                            defer { checkingRadarr = false }
                            do {
                                let client = try RadarrClient(address: radarrAddress, apiKey: radarrAPIKey)
                                let options = try await client.testConnection()
                                guard RadarrSecretStore.save(radarrAPIKey) else {
                                    radarrStatus = "Impossibile salvare la chiave nel portachiavi."
                                    return
                                }
                                radarrFolders = options.folders
                                radarrProfiles = options.profiles
                                SharedSettings.shared.publish()
                                if !options.folders.contains(where: { $0.path == radarrRootFolder }),
                                   let first = options.folders.first { radarrRootFolder = first.path }
                                if !options.profiles.contains(where: { String($0.id) == radarrProfileRaw }),
                                   let first = options.profiles.first { radarrProfileRaw = String(first.id) }
                                radarrStatus = options.folders.isEmpty || options.profiles.isEmpty
                                    ? "Radarr è collegato, ma non ha cartelle o profili qualità disponibili."
                                    : "Collegamento riuscito."
                            } catch {
                                radarrStatus = error.localizedDescription
                            }
                        }
                    }.disabled(checkingRadarr || radarrAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if checkingRadarr { ProgressView().controlSize(.small) }
                }
                if !radarrFolders.isEmpty {
                    Picker("Cartella film", selection: $radarrRootFolder) {
                        ForEach(radarrFolders) { folder in Text(folder.path).tag(folder.path) }
                    }
                }
                if !radarrProfiles.isEmpty {
                    Picker("Profilo qualità", selection: $radarrProfileRaw) {
                        ForEach(radarrProfiles) { profile in Text(profile.name).tag(String(profile.id)) }
                    }
                }
                if !radarrStatus.isEmpty { Text(radarrStatus).font(.caption).foregroundStyle(LoonaStyle.muted) }
            }
            .onChange(of: radarrRootFolder) { _ in SharedSettings.shared.publish() }
            .onChange(of: radarrProfileRaw) { _ in SharedSettings.shared.publish() }
            .task {
                await SharedSettings.shared.refreshFromServer()
                radarrAPIKey = RadarrSecretStore.load()
                if !radarrAPIKey.isEmpty, let client = try? RadarrClient(address: radarrAddress, apiKey: radarrAPIKey),
                   let options = try? await client.testConnection() {
                    radarrFolders = options.folders
                    radarrProfiles = options.profiles
                }
            }
            Divider()
            SonarrPreferences()
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text("IMDb").font(.headline).foregroundStyle(LoonaStyle.text)
                Text("Per uso personale non commerciale puoi importare i dataset ufficiali in formato TSV o TSV.GZ. Servono title.basics, title.ratings, title.crew, title.principals e name.basics nella stessa cartella.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                HStack {
                    InlineLink("Dataset ufficiali", destination: URL(string: "https://developer.imdb.com/non-commercial-datasets/")!)
                    Button("Importa cartella…", action: chooseFolder).disabled(imdb.importing)
                }
                if imdb.importing { ProgressView().controlSize(.small) }
                if !imdb.status.isEmpty {
                    Text(imdb.status).font(.caption).foregroundStyle(LoonaStyle.muted)
                } else {
                    Text(imdb.available ? "Catalogo locale disponibile" : "Nessun catalogo importato")
                        .font(.caption).foregroundStyle(LoonaStyle.muted)
                }
                Text("Information courtesy of IMDb (https://www.imdb.com). Used with permission.")
                    .font(.caption2).foregroundStyle(LoonaStyle.muted)
            }
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text("Rotten Tomatoes").font(.headline).foregroundStyle(LoonaStyle.text)
                Text("L’accesso ai punteggi per le app richiede un accordo di licenza. Un normale account non fornisce una chiave per questa integrazione.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                InlineLink("Richiedi licenza", destination: URL(string: "https://www.rottentomatoes.com/help_desk/licensing")!)
            }
        }
    }
}

