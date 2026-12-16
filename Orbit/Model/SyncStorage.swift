import Foundation

// Where the sync files live: a folder in Files, or a GitHub repository.
// Pure Foundation, so the logic tests can run it on the Mac CI runner (docs/sync-v2.md, "Storage").

enum SyncError: LocalizedError {
    case newerFormat
    case stillDownloading
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .newerFormat: return "Your sync files were saved by a newer Orbit. Update Orbit on this device."
        case .stillDownloading: return "Waiting for iCloud Drive to download the latest copy."
        case .unreadable(let name): return "Couldn't read \(name). Nothing was changed."
        }
    }
}

enum GitHubError: LocalizedError, Equatable {
    case badToken
    case noRepo(String)
    case noWriteAccess(String)
    case rateLimited(until: Date)
    case offline
    case server(Int, String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .badToken:
            return "GitHub didn't accept the token. It may have expired. Paste a new one in Settings › Sync."
        case .noRepo(let name):
            return "Orbit can't find \(name) on GitHub. Check the name, and that the token was given access to it."
        case .noWriteAccess(let name):
            return "The token can read \(name) but can't save to it. Give it Contents: Read and write."
        case .rateLimited(let until):
            let formatter = DateFormatter()
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return "GitHub asked Orbit to slow down. It'll try again at \(formatter.string(from: until))."
        case .offline:
            return "Couldn't reach GitHub. Orbit will try again when you're online."
        case .server(let code, let message):
            return message.isEmpty ? "GitHub had a problem (\(code)). Orbit will try again." : "GitHub said: \(message) (\(code))"
        case .badResponse:
            return "GitHub sent back something Orbit didn't understand. Nothing was changed."
        }
    }
}

// MARK: - Storage

struct SyncStorageEntry: Equatable {
    let name: String
    /// Changes whenever the file does (a blob SHA on GitHub; unused for folders).
    let version: String
}

protocol SyncStorage: AnyObject {
    /// Shown in Settings: the folder's name, or owner/repo.
    var displayName: String { get }
    /// The files there now.
    func list() throws -> [SyncStorageEntry]
    /// A file's bytes, or nil if it's gone.
    func read(_ entry: SyncStorageEntry) throws -> Data?
    /// Saves a file, replacing any with that name.
    func write(_ name: String, data: Data, message: String) throws
    /// Changes whenever any device saves. `fresh: false` may use what this storage already knows.
    func signature(fresh: Bool) throws -> String?
}

enum SyncFiles {
    /// The shared file of Orbit 1. Read once to move data over, never written.
    static let legacyName = "Orbit.json"
    static let proposalsName = "Orbit-proposals.json"
    static let devicePrefix = "Orbit-"

    static func isDeviceFile(_ name: String) -> Bool {
        name.hasPrefix(devicePrefix) && name.hasSuffix(".json") && name != proposalsName
    }

    static func isSyncFile(_ name: String) -> Bool {
        isDeviceFile(name) || name == legacyName
    }

    static func deviceFileName(_ deviceId: String) -> String {
        devicePrefix + deviceId + ".json"
    }
}

// MARK: - Folder (iCloud Drive or any Files location)

final class FolderStorage: SyncStorage {
    let url: URL

    init(url: URL) {
        self.url = url
    }

    var displayName: String { url.lastPathComponent }

    func list() throws -> [SyncStorageEntry] {
        Self.listNames(url).map { SyncStorageEntry(name: $0, version: "") }
    }

    func read(_ entry: SyncStorageEntry) throws -> Data? {
        try Self.readFile(url.appendingPathComponent(entry.name))
    }

    func write(_ name: String, data: Data, message: String) throws {
        let fileURL = url.appendingPathComponent(name)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinationError) { target in
            do {
                try data.write(to: target, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let error = coordinationError { throw error }
        if let error = writeError { throw error }
    }

    /// Names, sizes and dates of the sync files.
    func signature(fresh: Bool) throws -> String? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let names = Self.listNames(url).filter(SyncFiles.isSyncFile)
        guard !names.isEmpty else { return nil }
        return names.map { name -> String in
            let fileURL = url.appendingPathComponent(name)
            if let values = try? fileURL.resourceValues(forKeys: keys) {
                let stamp = values.contentModificationDate?.timeIntervalSince1970 ?? 0
                return "\(name):\(stamp)-\(values.fileSize ?? 0)"
            }
            return "\(name):placeholder"
        }.joined(separator: "|")
    }

    /// The names in the folder, as fresh as the system has them. iCloud placeholders count as their real names.
    static func listNames(_ folder: URL) -> [String] {
        let fm = FileManager.default
        var found: [String] = []
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: folder, options: [.immediatelyAvailableMetadataOnly], error: &coordinationError) { url in
            found = (try? fm.contentsOfDirectory(atPath: url.path)) ?? []
        }
        if found.isEmpty { found = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] }
        var names = Set<String>()
        for raw in found {
            if raw.hasPrefix(".") && raw.hasSuffix(".icloud") {
                names.insert(String(raw.dropFirst().dropLast(".icloud".count)))
            } else if !raw.hasPrefix(".") {
                names.insert(raw)
            }
        }
        return names.sorted()
    }

    /// Reads a file, waiting a little if iCloud hasn't downloaded it yet. Nil when there's none.
    static func readFile(_ fileURL: URL) throws -> Data? {
        let fm = FileManager.default
        let placeholder = fileURL.deletingLastPathComponent().appendingPathComponent("." + fileURL.lastPathComponent + ".icloud")
        if !fm.fileExists(atPath: fileURL.path) && fm.fileExists(atPath: placeholder.path) {
            try? fm.startDownloadingUbiquitousItem(at: fileURL)
            var waited = 0.0
            while !fm.fileExists(atPath: fileURL.path) && waited < 20 {
                Thread.sleep(forTimeInterval: 0.5)
                waited += 0.5
            }
            if !fm.fileExists(atPath: fileURL.path) { throw SyncError.stillDownloading }
        }

        var coordinationError: NSError?
        var outcome: Result<Data?, Error> = .success(nil)
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: fileURL, options: [], error: &coordinationError) { url in
            guard fm.fileExists(atPath: url.path) else { return }
            outcome = Result { try Data(contentsOf: url) }
        }
        if let error = coordinationError {
            if error.domain == NSCocoaErrorDomain && (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError) {
                return nil
            }
            throw error
        }
        return try outcome.get()
    }
}

// MARK: - GitHub repository

/// A repository named by the user, like "priyansh/orbit-data".
struct GitHubTarget: Codable, Equatable {
    var owner: String
    var repo: String

    var fullName: String { owner + "/" + repo }

    /// Takes "owner/repo", "github.com/owner/repo" or a full URL, with or without ".git".
    static func parse(_ text: String) -> GitHubTarget? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://", "www.", "github.com/", "github.com:", "git@github.com:"] where s.lowercased().hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count))
        }
        if s.hasSuffix("/") { s = String(s.dropLast()) }
        if s.lowercased().hasSuffix(".git") { s = String(s.dropLast(4)) }
        let parts = s.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2 else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let owner = parts[0]
        let repo = parts[1]
        guard !owner.isEmpty, !repo.isEmpty,
              owner.unicodeScalars.allSatisfy(allowed.contains),
              repo.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        return GitHubTarget(owner: owner, repo: repo)
    }
}

/// Keeps the sync files at the top of a GitHub repository, through the REST API.
/// Each save is one commit. Used from one serial queue only.
final class GitHubStorage: SyncStorage {
    static let apiBase = "https://api.github.com"

    static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        return URLSession(configuration: config)
    }()

    let target: GitHubTarget
    private let token: String
    private let session: URLSession

    /// name -> blob SHA, from the last listing (and this device's own saves since).
    private var entries: [String: String] = [:]
    private var listed = false
    private var etag: String?
    /// blob SHA -> bytes. A SHA always means the same bytes, so these never go stale.
    private var blobs: [String: Data] = [:]
    /// How many requests went out, for the tests.
    private(set) var requestCount = 0

    init(target: GitHubTarget, token: String, session: URLSession = GitHubStorage.defaultSession) {
        self.target = target
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    var displayName: String { target.fullName }

    private var repoPath: String { "/repos/\(target.owner)/\(target.repo)" }

    /// Checks that the repository is there and the token can see it.
    func check() throws {
        let response = try send("GET", repoPath)
        switch response.status {
        case 200: return
        default: throw problem(response, writing: false)
        }
    }

    func list() throws -> [SyncStorageEntry] {
        try refreshListing()
        return entries.keys.sorted().map { SyncStorageEntry(name: $0, version: entries[$0] ?? "") }
    }

    func read(_ entry: SyncStorageEntry) throws -> Data? {
        if let cached = blobs[entry.version] { return cached }
        let response = try send("GET", repoPath + "/git/blobs/" + entry.version)
        switch response.status {
        case 200:
            guard let object = try? JSONSerialization.jsonObject(with: response.body) as? [String: Any],
                  let content = object["content"] as? String else { throw GitHubError.badResponse }
            let encoding = object["encoding"] as? String ?? "base64"
            let data: Data?
            if encoding == "base64" {
                data = Data(base64Encoded: content, options: .ignoreUnknownCharacters)
            } else {
                data = content.data(using: .utf8)
            }
            guard let bytes = data else { throw GitHubError.badResponse }
            blobs[entry.version] = bytes
            return bytes
        case 404:
            return nil
        default:
            throw problem(response, writing: false)
        }
    }

    func write(_ name: String, data: Data, message: String) throws {
        if !listed { try refreshListing() }
        for attempt in 0..<2 {
            var body: [String: Any] = ["message": message, "content": data.base64EncodedString()]
            if let sha = entries[name] { body["sha"] = sha }
            let response = try send("PUT", repoPath + "/contents/" + name, json: body)
            switch response.status {
            case 200, 201:
                guard let object = try? JSONSerialization.jsonObject(with: response.body) as? [String: Any],
                      let content = object["content"] as? [String: Any],
                      let sha = content["sha"] as? String else { throw GitHubError.badResponse }
                entries[name] = sha
                blobs[sha] = data
                return
            case 409 where attempt == 0, 422 where attempt == 0:
                // The file changed since Orbit last looked (or wasn't there yet): look again and retry once.
                etag = nil
                try refreshListing()
                continue
            default:
                throw problem(response, writing: true)
            }
        }
        throw GitHubError.server(409, "The sync file kept changing while Orbit saved it")
    }

    func signature(fresh: Bool) throws -> String? {
        if fresh || !listed { try refreshListing() }
        let names = entries.keys.filter(SyncFiles.isSyncFile).sorted()
        guard !names.isEmpty else { return nil }
        return names.map { "\($0):\(entries[$0] ?? "")" }.joined(separator: "|")
    }

    /// Lists the top of the repository. Asks "has it changed?" first, so an unchanged repo costs nothing.
    private func refreshListing() throws {
        let response = try send("GET", repoPath + "/contents", etag: listed ? etag : nil)
        switch response.status {
        case 304:
            return
        case 200:
            guard let items = try? JSONSerialization.jsonObject(with: response.body) as? [[String: Any]] else {
                throw GitHubError.badResponse
            }
            var found: [String: String] = [:]
            for item in items where (item["type"] as? String) == "file" {
                if let name = item["name"] as? String, let sha = item["sha"] as? String {
                    found[name] = sha
                }
            }
            entries = found
            etag = response.headers["etag"]
            listed = true
            let live = Set(found.values)
            blobs = blobs.filter { live.contains($0.key) }
        case 404 where Self.message(response.body).lowercased().contains("empty"):
            // A brand-new repository with no files yet.
            entries = [:]
            etag = nil
            listed = true
        default:
            throw problem(response, writing: false)
        }
    }

    // MARK: HTTP

    struct Response {
        let status: Int
        let body: Data
        /// Lower-cased names.
        let headers: [String: String]
    }

    private func send(_ method: String, _ path: String, json: [String: Any]? = nil, etag: String? = nil) throws -> Response {
        guard let url = URL(string: Self.apiBase + path) else { throw GitHubError.badResponse }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("Orbit-Planner", forHTTPHeaderField: "User-Agent")
        if let etag = etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let json = json {
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let box = ResponseBox()
        let semaphore = DispatchSemaphore(value: 0)
        session.dataTask(with: request) { data, response, error in
            box.data = data
            box.response = response
            box.error = error
            semaphore.signal()
        }.resume()
        semaphore.wait()
        requestCount += 1

        if let error = box.error {
            if error is URLError { throw GitHubError.offline }
            throw error
        }
        guard let http = box.response as? HTTPURLResponse else { throw GitHubError.badResponse }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let k = key as? String { headers[k.lowercased()] = "\(value)" }
        }
        return Response(status: http.statusCode, body: box.data ?? Data(), headers: headers)
    }

    private final class ResponseBox {
        var data: Data?
        var response: URLResponse?
        var error: Error?
    }

    private static func message(_ body: Data) -> String {
        (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["message"] as? String ?? ""
    }

    private func problem(_ response: Response, writing: Bool) -> Error {
        let message = Self.message(response.body)
        let limited = response.status == 429
            || (response.status == 403 && (response.headers["x-ratelimit-remaining"] == "0"
                || response.headers["retry-after"] != nil
                || message.lowercased().contains("rate limit")))
        if limited {
            var until = Date().addingTimeInterval(60)
            if let retry = response.headers["retry-after"], let seconds = Double(retry) {
                until = Date().addingTimeInterval(max(seconds, 1))
            } else if let reset = response.headers["x-ratelimit-reset"], let stamp = Double(reset) {
                until = max(Date(timeIntervalSince1970: stamp), Date().addingTimeInterval(5))
            }
            return GitHubError.rateLimited(until: until)
        }
        switch response.status {
        case 401: return GitHubError.badToken
        case 403: return writing ? GitHubError.noWriteAccess(target.fullName) : GitHubError.noRepo(target.fullName)
        case 404: return GitHubError.noRepo(target.fullName)
        default: return GitHubError.server(response.status, message)
        }
    }
}

// MARK: - One sync round, whatever the storage

struct SyncPaths {
    /// Orbit 1's merge base, read once when moving from Orbit.json.
    let base: URL
    /// What this device keeps for itself between syncs.
    let state: URL
}

struct SyncCycleResult {
    let merged: AppData
    let signature: String?
    /// Whether this device's file was saved.
    let wrote: Bool
}

enum SyncRunner {
    struct Contents {
        var devices: [SyncDeviceFile] = []
        var legacy: SyncEnvelope?
    }

    private struct FormatProbe: Decodable {
        let format: Int
    }

    static func readContents(_ storage: SyncStorage) throws -> Contents {
        var contents = Contents()
        let entries = try storage.list()
        let decoder = SyncCoding.decoder()
        for entry in entries where SyncFiles.isDeviceFile(entry.name) {
            guard let raw = try storage.read(entry) else { continue }
            let probe = try? JSONDecoder().decode(FormatProbe.self, from: raw)
            if let format = probe?.format, format > SyncV2.format { throw SyncError.newerFormat }
            guard let file = try? decoder.decode(SyncDeviceFile.self, from: raw) else { throw SyncError.unreadable(entry.name) }
            contents.devices.append(file)
        }
        if let entry = entries.first(where: { $0.name == SyncFiles.legacyName }), let raw = try storage.read(entry) {
            guard let envelope = try? JSONDecoder().decode(SyncEnvelope.self, from: raw) else { throw SyncError.unreadable(SyncFiles.legacyName) }
            if envelope.format > SyncMerge.format { throw SyncError.newerFormat }
            contents.legacy = envelope
        }
        return contents
    }

    /// What the other devices have saved there, for the "already has Orbit data" question. Nil when there's nothing.
    static func snapshot(_ storage: SyncStorage, deviceId: String, template: AppData) throws -> FolderSnapshot? {
        let contents = try readContents(storage)
        let files = contents.devices.filter { $0.device.id != deviceId } + (contents.legacy.map { [SyncV2.legacyFile($0)] } ?? [])
        guard let newest = files.max(by: { $0.savedAt < $1.savedAt }) else { return nil }
        let merged = SyncV2.view(files, template: template)
        return FolderSnapshot(deviceName: newest.device.name, updatedAt: newest.savedAt, data: merged.data)
    }

    /// Read every device file, record this device's changes, merge, save this device's file.
    static func cycle(storage: SyncStorage, local: AppData, choice: SyncConnectChoice?, device: SyncDeviceInfo,
                      paths: SyncPaths, now: Date = Date()) throws -> SyncCycleResult {
        let contents = try readContents(storage)
        let ownOnDisk = contents.devices.first { $0.device.id == device.id }
        var others = contents.devices.filter { $0.device.id != device.id }
        if let legacy = contents.legacy { others.append(SyncV2.legacyFile(legacy)) }

        var data = local
        var state: SyncLocalState
        if let choice = choice {
            state = SyncLocalState(deviceId: device.id)
            data = SyncV2.connect(choice, local: local, state: &state, others: others, now: now)
        } else if let saved = readState(paths.state), saved.deviceId == device.id {
            state = saved
        } else if let own = ownOnDisk {
            // This device's notes are gone but its file is there: keep its records and take the others' view.
            state = SyncLocalState(deviceId: device.id)
            state.own = own.records
            data = SyncV2.connect(.useFolderCopy, local: local, state: &state, others: others, now: now)
            state.own = own.records
        } else if let legacy = contents.legacy {
            // First sync since moving from Orbit 1: fold Orbit.json in the old way, once.
            state = SyncLocalState(deviceId: device.id)
            data = SyncV2.upgrade(local: local, base: readBase(paths.base), envelope: legacy, state: &state, now: now)
        } else {
            state = SyncLocalState(deviceId: device.id)
        }

        let before = state.own
        let merged = SyncV2.cycle(local: data, state: &state, others: others, now: now)

        var wrote = false
        if ownOnDisk == nil || ownOnDisk?.records != state.own || state.own != before {
            let file = SyncV2.ownFile(state, deviceName: device.name, app: device.app, now: now)
            let raw = try SyncCoding.encoder(pretty: true).encode(file)
            try storage.write(SyncFiles.deviceFileName(device.id), data: raw, message: "Orbit: saved from \(device.name)")
            wrote = true
        }
        writeState(state, to: paths.state)
        return SyncCycleResult(merged: merged, signature: try? storage.signature(fresh: false), wrote: wrote)
    }

    static func readBase(_ url: URL) -> AppData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: raw)
    }

    static func readState(_ url: URL) -> SyncLocalState? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? SyncCoding.decoder().decode(SyncLocalState.self, from: raw)
    }

    static func writeState(_ state: SyncLocalState, to url: URL) {
        if let raw = try? SyncCoding.encoder().encode(state) {
            try? raw.write(to: url, options: .atomic)
        }
    }

    static func describe(_ error: Error) -> String {
        if let gitHub = error as? GitHubError, let text = gitHub.errorDescription { return text }
        if let syncError = error as? SyncError, let text = syncError.errorDescription { return text }
        if error is DecodingError { return "A sync file couldn't be read. Nothing was changed." }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && (ns.code == NSFileReadNoPermissionError || ns.code == NSFileWriteNoPermissionError) {
            return "Orbit can't open the sync folder anymore. Choose it again in Settings."
        }
        return "Couldn't sync: \(ns.localizedDescription)"
    }
}
