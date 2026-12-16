import Foundation
import UIKit

enum SyncError: LocalizedError {
    case newerFormat
    case stillDownloading
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .newerFormat: return "The sync folder was saved by a newer Orbit. Update Orbit on this device."
        case .stillDownloading: return "Waiting for iCloud Drive to download the latest copy."
        case .unreadable(let name): return "Couldn't read \(name) in the sync folder. Nothing was changed."
        }
    }
}

/// Keeps Orbit's data in a folder the user picks (iCloud Drive, or any Files location).
/// Each device writes only its own file there and reads the others' (sync format 2, docs/sync-v2.md).
final class SyncEngine: ObservableObject {
    enum State: Equatable {
        case off
        case idle
        case syncing
        case failed(String)
    }

    enum StartChoice {
        case useFolderCopy
        case mergeBoth
        case keepThisDevice

        var v2: SyncConnectChoice {
            switch self {
            case .useFolderCopy: return .useFolderCopy
            case .mergeBoth: return .mergeBoth
            case .keepThisDevice: return .keepThisDevice
            }
        }
    }

    @Published private(set) var state: State = .off
    @Published private(set) var folderName: String?
    @Published private(set) var lastSynced: Date?
    @Published private var demoOn = false

    /// The shared file of Orbit 1. Read once to move data over, never written.
    static let fileName = "Orbit.json"
    static let proposalsName = "Orbit-proposals.json"
    static let devicePrefix = "Orbit-"

    private let namespace: String
    private let queue: DispatchQueue
    private let baseURL: URL
    private let stateURL: URL
    private let defaults = UserDefaults.standard
    private weak var store: AppStore?
    private var folderURL: URL?
    private var accessing = false
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var running = false
    private var rerun = false
    private var nextChoice: StartChoice?
    private var syncedChangeCount = -1
    private var remoteSignature: String?
    private var waiters: [() -> Void] = []
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var bookmarkKey: String { "orbit.sync.bookmark." + namespace }
    private var lastSyncedKey: String { "orbit.sync.last." + namespace }
    private var deviceIdKey: String { "orbit.sync.device." + namespace }

    init(namespace: String = "main") {
        self.namespace = namespace
        queue = DispatchQueue(label: "app.orbit.sync." + namespace, qos: .utility)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        baseURL = support.appendingPathComponent("orbit-sync-base-\(namespace).json")
        stateURL = support.appendingPathComponent("orbit-sync-v2-\(namespace).json")
    }

    var isOn: Bool { folderURL != nil || demoOn }

    var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    var statusText: String {
        switch state {
        case .off:
            return "Keep your plans on all your devices"
        case .syncing:
            return "Syncing…"
        case .failed(let message):
            return message
        case .idle:
            guard let last = lastSynced else { return "\(folderName ?? "Folder") · waiting to sync" }
            let ago: String
            if Date().timeIntervalSince(last) < 45 {
                ago = "just now"
            } else {
                let formatter = RelativeDateTimeFormatter()
                formatter.unitsStyle = .full
                ago = formatter.localizedString(for: last, relativeTo: Date())
            }
            return "\(folderName ?? "Folder") · synced \(ago)"
        }
    }

    /// This install's id in the sync folder. Made once, kept across launches.
    private var deviceId: String {
        if let id = defaults.string(forKey: deviceIdKey) { return id }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: deviceIdKey)
        return id
    }

    // MARK: Setup

    /// Hooks the engine to the store and, if a folder was chosen before, reopens it.
    func attach(_ store: AppStore, restore: Bool = true) {
        guard self.store == nil else { return }
        self.store = store
        store.onLocalChange = { [weak self] in self?.scheduleSync() }
        guard restore, let bookmark = defaults.data(forKey: bookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            defaults.removeObject(forKey: bookmarkKey)
            state = .failed("Orbit lost access to the sync folder. Choose it again in Settings.")
            return
        }
        open(url)
        if stale, let fresh = try? url.bookmarkData() {
            defaults.set(fresh, forKey: bookmarkKey)
        }
        lastSynced = defaults.object(forKey: lastSyncedKey) as? Date
        state = .idle
        startTimer()
        sync()
    }

    /// Looks inside a folder the user just picked. Calls back on the main queue with what Orbit data it holds, if any.
    func inspect(_ folder: URL, completion: @escaping (Result<FolderSnapshot?, Error>) -> Void) {
        let scoped = folder.startAccessingSecurityScopedResource()
        let template = store?.data ?? AppData()
        let me = deviceId
        queue.async {
            let result = Result { () -> FolderSnapshot? in
                let contents = try Self.readFolder(folder)
                let files = contents.devices.filter { $0.device.id != me } + (contents.legacy.map { [SyncV2.legacyFile($0)] } ?? [])
                guard let newest = files.max(by: { $0.savedAt < $1.savedAt }) else { return nil }
                let merged = SyncV2.view(files, template: template)
                return FolderSnapshot(deviceName: newest.device.name, updatedAt: newest.savedAt, data: merged.data)
            }
            if scoped { folder.stopAccessingSecurityScopedResource() }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Starts syncing with a folder. `remote` is what `inspect` found; the folder is read again when syncing.
    func connect(_ folder: URL, choice: StartChoice, remote: FolderSnapshot?, completion: (() -> Void)? = nil) {
        open(folder)
        if let bookmark = try? folder.bookmarkData() {
            defaults.set(bookmark, forKey: bookmarkKey)
        }
        nextChoice = choice
        remoteSignature = nil
        state = .idle
        startTimer()
        sync(completion: completion)
    }

    /// Stops syncing. Data stays on this device and in the folder.
    func disconnect() {
        timer?.invalidate()
        timer = nil
        pending?.cancel()
        pending = nil
        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: lastSyncedKey)
        let baseURL = self.baseURL
        let stateURL = self.stateURL
        queue.async {
            try? FileManager.default.removeItem(at: baseURL)
            try? FileManager.default.removeItem(at: stateURL)
        }
        closeFolder()
        demoOn = false
        lastSynced = nil
        remoteSignature = nil
        nextChoice = nil
        state = .off
    }

    /// Screenshot mode only: shows the "on" state without a real folder.
    func showDemoState() {
        demoOn = true
        folderName = "Orbit"
        lastSynced = Date().addingTimeInterval(-120)
        state = .idle
    }

    private func open(_ url: URL) {
        closeFolder()
        accessing = url.startAccessingSecurityScopedResource()
        folderURL = url
        folderName = url.lastPathComponent
    }

    private func closeFolder() {
        if accessing, let url = folderURL {
            url.stopAccessingSecurityScopedResource()
        }
        accessing = false
        folderURL = nil
        folderName = nil
    }

    // MARK: Scheduling

    private func scheduleSync() {
        guard folderURL != nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    /// Sends anything not yet synced right away (used when the app goes to the background).
    func flush() {
        guard folderURL != nil, let store = store else { return }
        if pending != nil || store.changeCount != syncedChangeCount {
            sync()
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Cheap check for changes made on another device.
    func poll() {
        guard let folder = folderURL, !running else { return }
        queue.async {
            let signature = Self.signature(of: folder)
            DispatchQueue.main.async {
                if signature != self.remoteSignature { self.sync() }
            }
        }
    }

    // MARK: Sync

    func sync(completion: (() -> Void)? = nil) {
        if let completion = completion { waiters.append(completion) }
        pending?.cancel()
        pending = nil
        guard let store = store, let folder = folderURL else {
            finishWaiters()
            return
        }
        if running {
            rerun = true
            return
        }
        running = true
        state = .syncing
        let local = store.data
        let changeCount = store.changeCount
        let choice = nextChoice
        nextChoice = nil
        let device = SyncDeviceInfo(id: deviceId, name: UIDevice.current.name, app: "Orbit for iPhone")
        let paths = Paths(base: baseURL, state: stateURL)

        beginBackgroundWork()

        queue.async {
            let outcome = Result { try Self.cycle(folder: folder, local: local, choice: choice, device: device, paths: paths) }
            DispatchQueue.main.async {
                self.running = false
                switch outcome {
                case .success(let result):
                    if store.changeCount == changeCount {
                        if result.merged != local { store.applySynced(result.merged) }
                        self.syncedChangeCount = store.changeCount
                    } else {
                        // Something changed while we were syncing: keep both, then sync again.
                        store.applySynced(SyncMerge.merge(base: local, local: store.data, remote: result.merged))
                        self.rerun = true
                    }
                    self.remoteSignature = result.signature
                    let now = Date()
                    self.lastSynced = now
                    self.defaults.set(now, forKey: self.lastSyncedKey)
                    self.state = self.folderURL == nil ? .off : .idle
                case .failure(let error):
                    if let choice = choice { self.nextChoice = choice }
                    self.state = .failed(Self.describe(error))
                }
                if self.rerun && self.folderURL != nil {
                    self.rerun = false
                    self.sync()
                } else {
                    self.rerun = false
                    self.endBackgroundWork()
                    self.finishWaiters()
                }
            }
        }
    }

    /// Lets a sync that started just before the app was closed finish in the background.
    private func beginBackgroundWork() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Orbit sync") { [weak self] in
            self?.endBackgroundWork()
        }
    }

    private func endBackgroundWork() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func finishWaiters() {
        let list = waiters
        waiters = []
        list.forEach { $0() }
    }

    private struct Paths {
        let base: URL
        let state: URL
    }

    private struct CycleResult {
        let merged: AppData
        let signature: String?
    }

    /// Read every device file, record this device's changes, merge, write this device's file. Runs on the sync queue.
    private static func cycle(folder: URL, local: AppData, choice: StartChoice?, device: SyncDeviceInfo, paths: Paths) throws -> CycleResult {
        let contents = try readFolder(folder)
        let ownOnDisk = contents.devices.first { $0.device.id == device.id }
        var others = contents.devices.filter { $0.device.id != device.id }
        if let legacy = contents.legacy { others.append(SyncV2.legacyFile(legacy)) }
        let now = Date()

        var data = local
        var state: SyncLocalState
        if let choice = choice {
            state = SyncLocalState(deviceId: device.id)
            data = SyncV2.connect(choice.v2, local: local, state: &state, others: others, now: now)
        } else if let saved = readState(paths.state), saved.deviceId == device.id {
            state = saved
        } else if let own = ownOnDisk {
            // This device's notes are gone but its file is there: keep its records and take the folder's view.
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

        if ownOnDisk == nil || ownOnDisk?.records != state.own || state.own != before {
            let file = SyncV2.ownFile(state, deviceName: device.name, app: device.app, now: now)
            try writeDeviceFile(file, to: folder.appendingPathComponent(devicePrefix + device.id + ".json"))
        }
        writeState(state, to: paths.state)
        return CycleResult(merged: merged, signature: signature(of: folder))
    }

    // MARK: File access

    private struct FolderContents {
        var devices: [SyncDeviceFile] = []
        var legacy: SyncEnvelope?
    }

    /// The names in the folder, as fresh as the system has them. iCloud placeholders count as their real names.
    private static func listNames(_ folder: URL) -> [String] {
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

    private static func isDeviceFile(_ name: String) -> Bool {
        name.hasPrefix(devicePrefix) && name.hasSuffix(".json") && name != proposalsName
    }

    private static func readFolder(_ folder: URL) throws -> FolderContents {
        var contents = FolderContents()
        let names = listNames(folder)
        let decoder = SyncCoding.decoder()
        for name in names where isDeviceFile(name) {
            guard let raw = try readFile(folder.appendingPathComponent(name)) else { continue }
            let probe = try? JSONDecoder().decode(FormatProbe.self, from: raw)
            if let format = probe?.format, format > SyncV2.format { throw SyncError.newerFormat }
            guard let file = try? decoder.decode(SyncDeviceFile.self, from: raw) else { throw SyncError.unreadable(name) }
            contents.devices.append(file)
        }
        if names.contains(fileName), let raw = try readFile(folder.appendingPathComponent(fileName)) {
            guard let envelope = try? JSONDecoder().decode(SyncEnvelope.self, from: raw) else { throw SyncError.unreadable(fileName) }
            if envelope.format > SyncMerge.format { throw SyncError.newerFormat }
            contents.legacy = envelope
        }
        return contents
    }

    private struct FormatProbe: Decodable {
        let format: Int
    }

    /// Reads a file, waiting a little if iCloud hasn't downloaded it yet. Nil when there's none.
    private static func readFile(_ fileURL: URL) throws -> Data? {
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

    private static func writeDeviceFile(_ file: SyncDeviceFile, to fileURL: URL) throws {
        let raw = try SyncCoding.encoder(pretty: true).encode(file)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordinationError) { url in
            do {
                try raw.write(to: url, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let error = coordinationError { throw error }
        if let error = writeError { throw error }
    }

    private static func readBase(_ url: URL) -> AppData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: raw)
    }

    private static func readState(_ url: URL) -> SyncLocalState? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? SyncCoding.decoder().decode(SyncLocalState.self, from: raw)
    }

    private static func writeState(_ state: SyncLocalState, to url: URL) {
        if let raw = try? SyncCoding.encoder().encode(state) {
            try? raw.write(to: url, options: .atomic)
        }
    }

    /// Names, sizes and dates of the sync files: changes when any device saves.
    static func signature(of folder: URL) -> String? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        let names = listNames(folder).filter { isDeviceFile($0) || $0 == fileName }
        guard !names.isEmpty else { return nil }
        return names.map { name -> String in
            let url = folder.appendingPathComponent(name)
            if let values = try? url.resourceValues(forKeys: keys) {
                let stamp = values.contentModificationDate?.timeIntervalSince1970 ?? 0
                return "\(name):\(stamp)-\(values.fileSize ?? 0)"
            }
            return "\(name):placeholder"
        }.joined(separator: "|")
    }

    static func describe(_ error: Error) -> String {
        if let syncError = error as? SyncError, let text = syncError.errorDescription { return text }
        if error is DecodingError { return "The sync file couldn't be read. Nothing was changed." }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && (ns.code == NSFileReadNoPermissionError || ns.code == NSFileWriteNoPermissionError) {
            return "Orbit can't open the sync folder anymore. Choose it again in Settings."
        }
        return "Couldn't sync: \(ns.localizedDescription)"
    }
}
