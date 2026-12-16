import Foundation
import UIKit
import BackgroundTasks
import Security

/// Keeps Orbit's data in sync through a folder the user picks (iCloud Drive or any Files location)
/// or a GitHub repository. Each device writes only its own file and reads the others'
/// (sync format 2, docs/sync-v2.md).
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

    /// Where to sync.
    enum Location {
        case folder(URL)
        case gitHub(GitHubTarget, token: String)

        var name: String {
            switch self {
            case .folder(let url): return url.lastPathComponent
            case .gitHub(let target, _): return target.fullName
            }
        }
    }

    enum Kind: Equatable {
        case folder
        case gitHub
    }

    /// The engine the app uses (the self-test makes its own).
    static let live = SyncEngine()
    /// Background App Refresh task, listed in Info.plist under BGTaskSchedulerPermittedIdentifiers.
    static let refreshTaskId = "app.orbit.sync.refresh"

    @Published private(set) var state: State = .off
    /// The folder's name, or owner/repo.
    @Published private(set) var folderName: String?
    @Published private(set) var kind: Kind?
    @Published private(set) var lastSynced: Date?
    @Published private var demoOn = false

    static let fileName = SyncFiles.legacyName
    static let proposalsName = SyncFiles.proposalsName
    static let devicePrefix = SyncFiles.devicePrefix

    /// How GitHub is reached. The self-test swaps in a fake.
    var gitHubSession: URLSession = GitHubStorage.defaultSession

    private let namespace: String
    private let queue: DispatchQueue
    private let baseURL: URL
    private let stateURL: URL
    private let defaults = UserDefaults.standard
    private weak var store: AppStore?
    private var storage: SyncStorage?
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
    /// GitHub asked Orbit to wait until then.
    private var pausedUntil: Date?
    private var lastWriteAt: Date?

    private var bookmarkKey: String { "orbit.sync.bookmark." + namespace }
    private var gitHubKey: String { "orbit.sync.github." + namespace }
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

    var isOn: Bool { storage != nil || demoOn }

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
            let place = folderName ?? (kind == .gitHub ? "GitHub" : "Folder")
            guard let last = lastSynced else { return "\(place) · waiting to sync" }
            let ago: String
            if Date().timeIntervalSince(last) < 45 {
                ago = "just now"
            } else {
                let formatter = RelativeDateTimeFormatter()
                formatter.unitsStyle = .full
                ago = formatter.localizedString(for: last, relativeTo: Date())
            }
            return "\(place) · synced \(ago)"
        }
    }

    /// This install's id in the sync files. Made once, kept across launches.
    private var deviceId: String {
        if let id = defaults.string(forKey: deviceIdKey) { return id }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: deviceIdKey)
        return id
    }

    // MARK: Setup

    /// Hooks the engine to the store and, if sync was set up before, reopens it.
    func attach(_ store: AppStore, restore: Bool = true) {
        guard self.store == nil else { return }
        self.store = store
        store.onLocalChange = { [weak self] in self?.scheduleSync() }
        guard restore else { return }
        if let bookmark = defaults.data(forKey: bookmarkKey) {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
                defaults.removeObject(forKey: bookmarkKey)
                state = .failed("Orbit lost access to the sync folder. Choose it again in Settings.")
                return
            }
            openFolder(url)
            if stale, let fresh = try? url.bookmarkData() {
                defaults.set(fresh, forKey: bookmarkKey)
            }
        } else if let raw = defaults.data(forKey: gitHubKey),
                  let target = try? JSONDecoder().decode(GitHubTarget.self, from: raw) {
            guard let token = TokenVault.load(account: namespace) else {
                state = .failed("Orbit lost the GitHub token. Paste it again in Settings › Sync.")
                return
            }
            openGitHub(target, token: token)
        } else {
            return
        }
        lastSynced = defaults.object(forKey: lastSyncedKey) as? Date
        state = .idle
        startTimer()
        sync()
    }

    /// Looks at a folder the user just picked. Calls back on the main queue with what Orbit data it holds, if any.
    func inspect(_ folder: URL, completion: @escaping (Result<FolderSnapshot?, Error>) -> Void) {
        inspect(.folder(folder), completion: completion)
    }

    /// Looks at a folder or repository before syncing with it: checks it can be reached and finds any Orbit data.
    func inspect(_ location: Location, completion: @escaping (Result<FolderSnapshot?, Error>) -> Void) {
        let template = store?.data ?? AppData()
        let me = deviceId
        let session = gitHubSession
        queue.async {
            let result: Result<FolderSnapshot?, Error>
            switch location {
            case .folder(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                result = Result { try SyncRunner.snapshot(FolderStorage(url: url), deviceId: me, template: template) }
                if scoped { url.stopAccessingSecurityScopedResource() }
            case .gitHub(let target, let token):
                let storage = GitHubStorage(target: target, token: token, session: session)
                result = Result {
                    try storage.check()
                    return try SyncRunner.snapshot(storage, deviceId: me, template: template)
                }
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Starts syncing with a folder. `remote` is what `inspect` found; the folder is read again when syncing.
    func connect(_ folder: URL, choice: StartChoice, remote: FolderSnapshot?, completion: (() -> Void)? = nil) {
        connect(.folder(folder), choice: choice, remote: remote, completion: completion)
    }

    func connect(_ location: Location, choice: StartChoice, remote: FolderSnapshot?, completion: (() -> Void)? = nil) {
        switch location {
        case .folder(let url):
            forgetGitHub()
            openFolder(url)
            if let bookmark = try? url.bookmarkData() {
                defaults.set(bookmark, forKey: bookmarkKey)
            }
        case .gitHub(let target, let token):
            defaults.removeObject(forKey: bookmarkKey)
            openGitHub(target, token: token)
            if let raw = try? JSONEncoder().encode(target) { defaults.set(raw, forKey: gitHubKey) }
            TokenVault.save(token, account: namespace)
        }
        nextChoice = choice
        remoteSignature = nil
        pausedUntil = nil
        lastWriteAt = nil
        state = .idle
        startTimer()
        sync(completion: completion)
    }

    /// Stops syncing. Data stays on this device and in the folder or repository.
    func disconnect() {
        timer?.invalidate()
        timer = nil
        pending?.cancel()
        pending = nil
        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: lastSyncedKey)
        forgetGitHub()
        let baseURL = self.baseURL
        let stateURL = self.stateURL
        queue.async {
            try? FileManager.default.removeItem(at: baseURL)
            try? FileManager.default.removeItem(at: stateURL)
        }
        closeStorage()
        demoOn = false
        lastSynced = nil
        remoteSignature = nil
        nextChoice = nil
        pausedUntil = nil
        state = .off
    }

    /// Screenshot mode only: shows the "on" state without a real folder.
    func showDemoState() {
        demoOn = true
        folderName = "Orbit"
        kind = .folder
        lastSynced = Date().addingTimeInterval(-120)
        state = .idle
    }

    private func openFolder(_ url: URL) {
        closeStorage()
        accessing = url.startAccessingSecurityScopedResource()
        folderURL = url
        storage = FolderStorage(url: url)
        folderName = url.lastPathComponent
        kind = .folder
    }

    private func openGitHub(_ target: GitHubTarget, token: String) {
        closeStorage()
        storage = GitHubStorage(target: target, token: token, session: gitHubSession)
        folderName = target.fullName
        kind = .gitHub
    }

    private func forgetGitHub() {
        defaults.removeObject(forKey: gitHubKey)
        TokenVault.delete(account: namespace)
    }

    private func closeStorage() {
        if accessing, let url = folderURL {
            url.stopAccessingSecurityScopedResource()
        }
        accessing = false
        folderURL = nil
        storage = nil
        folderName = nil
        kind = nil
    }

    // MARK: Scheduling

    private func scheduleSync() {
        guard storage != nil else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        pending = work
        var delay: TimeInterval = 2
        if kind == .gitHub {
            // Each save is a commit: wait for a pause in typing, and keep saves at least 20 seconds apart.
            delay = 5
            if let last = lastWriteAt { delay = max(delay, 20 - Date().timeIntervalSince(last)) }
        }
        if let paused = pausedUntil { delay = max(delay, paused.timeIntervalSinceNow) }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Sends anything not yet synced right away (used when the app goes to the background).
    func flush() {
        guard storage != nil, let store = store else { return }
        if let paused = pausedUntil, paused > Date() { return }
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

    /// Cheap check for changes made on another device. On GitHub an unchanged repo answers "not modified".
    func poll() {
        guard let storage = storage, !running else { return }
        if let paused = pausedUntil {
            guard paused <= Date() else { return }
            pausedUntil = nil
            sync()
            return
        }
        if isFailed, pending == nil, let store = store, store.changeCount != syncedChangeCount {
            // The last try failed with changes still to send: try again.
            sync()
            return
        }
        queue.async {
            guard let signature = try? storage.signature(fresh: true) else { return }
            DispatchQueue.main.async {
                if signature != self.remoteSignature { self.sync() }
            }
        }
    }

    // MARK: Background App Refresh

    /// Asks iOS to wake Orbit now and then while it's closed. iOS decides when.
    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskId)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 20 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Entry point for the app's Background App Refresh task.
    @MainActor
    static func runBackgroundRefresh() async {
        await live.backgroundRefresh(store: AppStore.live)
    }

    /// Run by iOS while Orbit is closed: bring in other devices' changes and set reminders for them.
    @MainActor
    func backgroundRefresh(store: AppStore) async {
        attach(store, restore: true)
        guard isOn else { return }
        Self.scheduleBackgroundRefresh()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = OnceFlag()
            sync {
                if once.claim() { done.resume() }
            }
            // iOS gives about 30 seconds.
            DispatchQueue.main.asyncAfter(deadline: .now() + 22) {
                if once.claim() { done.resume() }
            }
        }
        store.saveNow()
        await store.rescheduleNotificationsNow()
    }

    private final class OnceFlag {
        private var used = false
        func claim() -> Bool {
            if used { return false }
            used = true
            return true
        }
    }

    // MARK: Sync

    func sync(completion: (() -> Void)? = nil) {
        if let completion = completion { waiters.append(completion) }
        pending?.cancel()
        pending = nil
        guard let store = store, let storage = storage else {
            finishWaiters()
            return
        }
        if let paused = pausedUntil, paused > Date() {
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
        let paths = SyncPaths(base: baseURL, state: stateURL)

        beginBackgroundWork()

        queue.async {
            let outcome = Result { try SyncRunner.cycle(storage: storage, local: local, choice: choice?.v2, device: device, paths: paths) }
            DispatchQueue.main.async {
                self.running = false
                let stillHere = self.storage === storage
                switch outcome {
                case .success(let result) where stillHere:
                    if store.changeCount == changeCount {
                        if result.merged != local { store.applySynced(result.merged) }
                        self.syncedChangeCount = store.changeCount
                    } else {
                        // Something changed while we were syncing: keep both, then sync again.
                        store.applySynced(SyncMerge.merge(base: local, local: store.data, remote: result.merged))
                        self.rerun = true
                    }
                    if result.wrote { self.lastWriteAt = Date() }
                    self.remoteSignature = result.signature
                    let now = Date()
                    self.lastSynced = now
                    self.defaults.set(now, forKey: self.lastSyncedKey)
                    self.state = .idle
                case .success:
                    // Sync was turned off or moved while this round ran.
                    break
                case .failure(let error) where stillHere:
                    if let choice = choice { self.nextChoice = choice }
                    if let gitHub = error as? GitHubError, case .rateLimited(let until) = gitHub { self.pausedUntil = until }
                    self.state = .failed(Self.describe(error))
                case .failure:
                    break
                }
                if self.rerun && self.storage != nil {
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

    static func describe(_ error: Error) -> String {
        SyncRunner.describe(error)
    }
}

/// Keeps the GitHub token in the Keychain. If this signature can't use the Keychain,
/// falls back to a protected file that only Orbit can read.
enum TokenVault {
    private static let service = "app.orbit.sync.github"

    static func save(_ token: String, account: String) {
        delete(account: account)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(token.utf8),
            // Readable after the first unlock, so Background App Refresh can sync.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        if SecItemAdd(attributes as CFDictionary, nil) != errSecSuccess {
            writeFallback(token, account: account)
        }
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data, let token = String(data: data, encoding: .utf8) {
            return token
        }
        return readFallback(account: account)
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        try? FileManager.default.removeItem(at: fallbackURL(account))
    }

    private static func fallbackURL(_ account: String) -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return support.appendingPathComponent("orbit-sync-token-\(account)")
    }

    private static func writeFallback(_ token: String, account: String) {
        var url = fallbackURL(account)
        try? Data(token.utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private static func readFallback(account: String) -> String? {
        guard let data = try? Data(contentsOf: fallbackURL(account)) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
