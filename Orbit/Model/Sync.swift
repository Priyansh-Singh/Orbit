import Foundation
import UIKit

enum SyncError: LocalizedError {
    case newerFormat
    case stillDownloading

    var errorDescription: String? {
        switch self {
        case .newerFormat: return "The sync file was saved by a newer Orbit. Update Orbit on this device."
        case .stillDownloading: return "Waiting for iCloud Drive to download the latest copy."
        }
    }
}

/// Keeps Orbit's data in a folder the user picks (iCloud Drive, or any Files location).
/// Every device that points at the same folder stays in step: changes are merged, not overwritten.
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
    }

    @Published private(set) var state: State = .off
    @Published private(set) var folderName: String?
    @Published private(set) var lastSynced: Date?
    @Published private var demoOn = false

    static let fileName = "Orbit.json"

    private let namespace: String
    private let queue: DispatchQueue
    private let baseURL: URL
    private let defaults = UserDefaults.standard
    private weak var store: AppStore?
    private var folderURL: URL?
    private var accessing = false
    private var timer: Timer?
    private var pending: DispatchWorkItem?
    private var running = false
    private var rerun = false
    private var overwriteNext = false
    private var syncedChangeCount = -1
    private var remoteSignature: String?
    private var waiters: [() -> Void] = []
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var bookmarkKey: String { "orbit.sync.bookmark." + namespace }
    private var lastSyncedKey: String { "orbit.sync.last." + namespace }

    init(namespace: String = "main") {
        self.namespace = namespace
        queue = DispatchQueue(label: "app.orbit.sync." + namespace, qos: .utility)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        baseURL = support.appendingPathComponent("orbit-sync-base-\(namespace).json")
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

    /// Looks inside a folder the user just picked. Calls back on the main queue with its Orbit data, if any.
    func inspect(_ folder: URL, completion: @escaping (Result<SyncEnvelope?, Error>) -> Void) {
        let scoped = folder.startAccessingSecurityScopedResource()
        queue.async {
            let result = Result { try Self.readRemote(in: folder) }
            if scoped { folder.stopAccessingSecurityScopedResource() }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Starts syncing with a folder.
    func connect(_ folder: URL, choice: StartChoice, remote: SyncEnvelope?, completion: (() -> Void)? = nil) {
        guard let store = store else { return }
        open(folder)
        if let bookmark = try? folder.bookmarkData() {
            defaults.set(bookmark, forKey: bookmarkKey)
        }
        let baseURL = self.baseURL
        switch choice {
        case .useFolderCopy:
            if let remote = remote {
                var incoming = remote.data
                incoming.settings = store.data.settings
                incoming.dismissedTips = store.data.dismissedTips
                incoming.onboarded = true
                store.applySynced(incoming)
                let base = SyncMerge.shared(incoming)
                queue.async { Self.writeBase(base, to: baseURL) }
            } else {
                overwriteNext = true
            }
        case .mergeBoth:
            queue.async { try? FileManager.default.removeItem(at: baseURL) }
        case .keepThisDevice:
            overwriteNext = true
            queue.async { try? FileManager.default.removeItem(at: baseURL) }
        }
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
        queue.async { try? FileManager.default.removeItem(at: baseURL) }
        closeFolder()
        demoOn = false
        lastSynced = nil
        remoteSignature = nil
        overwriteNext = false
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
        let fileURL = folder.appendingPathComponent(Self.fileName)
        queue.async {
            let signature = Self.signature(of: fileURL)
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
        let overwrite = overwriteNext
        overwriteNext = false
        let device = UIDevice.current.name
        let baseURL = self.baseURL

        beginBackgroundWork()

        queue.async {
            let outcome = Result { try Self.cycle(folder: folder, local: local, overwrite: overwrite, device: device, baseURL: baseURL) }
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
                    if overwrite { self.overwriteNext = true }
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

    private struct CycleResult {
        let merged: AppData
        let signature: String?
    }

    /// Read the folder's copy, merge it with ours, write the result back. Runs on the sync queue.
    private static func cycle(folder: URL, local: AppData, overwrite: Bool, device: String, baseURL: URL) throws -> CycleResult {
        let fileURL = folder.appendingPathComponent(fileName)
        let remote = try readRemote(in: folder)
        if let remote = remote, remote.format > SyncMerge.format { throw SyncError.newerFormat }
        let base = overwrite ? nil : readBase(baseURL)

        var merged = local
        var needsWrite = true
        if let remote = remote, !overwrite {
            merged = SyncMerge.merge(base: base, local: local, remote: remote.data)
            needsWrite = SyncMerge.shared(merged) != SyncMerge.shared(remote.data)
        }

        // Two devices saved at the same moment: iCloud keeps both copies. Fold the extra ones in.
        if let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL), !conflicts.isEmpty {
            for version in conflicts {
                if let raw = try? Data(contentsOf: version.url),
                   let other = try? JSONDecoder().decode(SyncEnvelope.self, from: raw) {
                    merged = SyncMerge.merge(base: base, local: merged, remote: other.data)
                }
                version.isResolved = true
            }
            try? NSFileVersion.removeOtherVersionsOfItem(at: fileURL)
            needsWrite = true
        }

        let shared = SyncMerge.shared(merged)
        if needsWrite {
            try writeRemote(SyncEnvelope(format: SyncMerge.format, updatedAt: Date(), deviceName: device, data: shared), to: fileURL)
        }
        writeBase(shared, to: baseURL)
        return CycleResult(merged: merged, signature: signature(of: fileURL))
    }

    // MARK: File access

    /// Reads Orbit.json from a folder, waiting a little if iCloud hasn't downloaded it yet. Nil when there's none.
    static func readRemote(in folder: URL) throws -> SyncEnvelope? {
        let fm = FileManager.default
        let fileURL = folder.appendingPathComponent(fileName)
        let placeholder = folder.appendingPathComponent("." + fileName + ".icloud")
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
        var outcome: Result<SyncEnvelope?, Error> = .success(nil)
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: fileURL, options: [], error: &coordinationError) { url in
            guard fm.fileExists(atPath: url.path) else { return }
            do {
                let raw = try Data(contentsOf: url)
                outcome = .success(try JSONDecoder().decode(SyncEnvelope.self, from: raw))
            } catch {
                outcome = .failure(error)
            }
        }
        if let error = coordinationError {
            if error.domain == NSCocoaErrorDomain && (error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError) {
                return nil
            }
            throw error
        }
        return try outcome.get()
    }

    private static func writeRemote(_ envelope: SyncEnvelope, to fileURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let raw = try encoder.encode(envelope)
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

    private static func writeBase(_ data: AppData, to url: URL) {
        if let raw = try? JSONEncoder().encode(data) {
            try? raw.write(to: url, options: .atomic)
        }
    }

    static func signature(of fileURL: URL) -> String? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        if let values = try? fileURL.resourceValues(forKeys: keys) {
            let stamp = values.contentModificationDate?.timeIntervalSince1970 ?? 0
            return "\(stamp)-\(values.fileSize ?? 0)"
        }
        let placeholder = fileURL.deletingLastPathComponent().appendingPathComponent("." + fileURL.lastPathComponent + ".icloud")
        return FileManager.default.fileExists(atPath: placeholder.path) ? "placeholder" : nil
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
