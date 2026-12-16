import Foundation

/// An in-memory stand-in for the parts of GitHub's REST API that Orbit uses.
/// Only the logic tests and the simulator self-test talk to it; the app never does.
final class FakeGitHub {
    static let token = "fake-token"
    static let owner = "me"
    static let repo = "orbit-data"

    private static let lock = NSLock()
    private static var active: FakeGitHub?

    /// name -> (blob SHA, bytes)
    private(set) var files: [String: (sha: String, data: Data)] = [:]
    private var blobs: [String: Data] = [:]
    private var hasCommits = false
    private var counter = 0

    private(set) var listings = 0
    private(set) var notModified = 0
    private(set) var blobReads = 0
    private(set) var writes = 0
    private(set) var commitMessages: [String] = []

    /// The next listing answers with GitHub's rate-limit error.
    var rateLimitNext = false
    /// The next save answers 409, as if another save got there first.
    var conflictNextWrite = false

    /// Makes a new, empty repository and sends every api.github.com request to it.
    static func start() -> FakeGitHub {
        let server = FakeGitHub()
        lock.lock()
        active = server
        lock.unlock()
        return server
    }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeGitHubProtocol.self] + (config.protocolClasses ?? [])
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    static func target() -> GitHubTarget {
        GitHubTarget(owner: owner, repo: repo)
    }

    /// Adds a file as if it were committed some other way (a README, another app's file).
    func put(_ name: String, _ text: String) {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        let data = Data(text.utf8)
        let sha = nextSha()
        files[name] = (sha, data)
        blobs[sha] = data
        hasCommits = true
    }

    func text(_ name: String) -> String? {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return files[name].flatMap { String(data: $0.data, encoding: .utf8) }
    }

    func names() -> [String] {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return files.keys.sorted()
    }

    fileprivate static func handle(_ request: URLRequest, body: Data?) -> (Int, [String: String], Data) {
        lock.lock()
        defer { lock.unlock() }
        guard let server = active else { return (500, [:], Data()) }
        return server.respond(request, body: body)
    }

    private func nextSha() -> String {
        counter += 1
        return String(format: "%040x", counter)
    }

    private func json(_ status: Int, _ object: Any, headers: [String: String] = [:]) -> (Int, [String: String], Data) {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        var all = headers
        all["Content-Type"] = "application/json; charset=utf-8"
        return (status, all, data)
    }

    private func respond(_ request: URLRequest, body: Data?) -> (Int, [String: String], Data) {
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer " + Self.token else {
            return json(401, ["message": "Bad credentials"])
        }
        guard let url = request.url else { return json(400, ["message": "Bad request"]) }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 3, parts[0] == "repos", parts[1] == Self.owner, parts[2] == Self.repo else {
            return json(404, ["message": "Not Found"])
        }
        let rest = Array(parts.dropFirst(3))
        let method = request.httpMethod ?? "GET"

        if method == "GET" && rest.isEmpty {
            return json(200, ["full_name": Self.owner + "/" + Self.repo, "private": true, "default_branch": "main"])
        }

        if method == "GET" && rest == ["contents"] {
            if rateLimitNext {
                rateLimitNext = false
                let reset = Int(Date().timeIntervalSince1970) + 120
                return json(403, ["message": "API rate limit exceeded"],
                            headers: ["x-ratelimit-remaining": "0", "x-ratelimit-reset": "\(reset)"])
            }
            listings += 1
            guard hasCommits else { return json(404, ["message": "This repository is empty."]) }
            let names = files.keys.sorted()
            let etag = "\"" + names.map { "\($0)=\(files[$0]!.sha)" }.joined(separator: ",").hashValue.description + "\""
            if request.value(forHTTPHeaderField: "If-None-Match") == etag {
                notModified += 1
                return (304, ["ETag": etag], Data())
            }
            let items: [[String: Any]] = names.map { name in
                ["name": name, "path": name, "sha": files[name]!.sha, "size": files[name]!.data.count, "type": "file"]
            }
            return json(200, items, headers: ["ETag": etag])
        }

        if method == "GET" && rest.count == 3 && rest[0] == "git" && rest[1] == "blobs" {
            guard let data = blobs[rest[2]] else { return json(404, ["message": "Not Found"]) }
            blobReads += 1
            // GitHub wraps base64 at 60 characters.
            let encoded = data.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
            return json(200, ["sha": rest[2], "size": data.count, "encoding": "base64", "content": encoded + "\n"])
        }

        if method == "PUT" && rest.count == 2 && rest[0] == "contents" {
            let name = rest[1]
            guard let raw = body,
                  let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  let message = object["message"] as? String,
                  let content = object["content"] as? String,
                  let data = Data(base64Encoded: content) else {
                return json(422, ["message": "Invalid request."])
            }
            if conflictNextWrite {
                conflictNextWrite = false
                // Someone else saved this file first.
                let sha = nextSha()
                let theirs = Data("{}".utf8)
                files[name] = (sha, theirs)
                blobs[sha] = theirs
                hasCommits = true
                return json(409, ["message": "\(name) does not match \(object["sha"] as? String ?? "")"])
            }
            let given = object["sha"] as? String
            if let existing = files[name] {
                guard let sha = given else { return json(422, ["message": "Invalid request.\n\n\"sha\" wasn't supplied."]) }
                guard sha == existing.sha else { return json(409, ["message": "\(name) does not match \(sha)"]) }
            }
            let created = files[name] == nil
            let sha = nextSha()
            files[name] = (sha, data)
            blobs[sha] = data
            hasCommits = true
            writes += 1
            commitMessages.append(message)
            return json(created ? 201 : 200, ["content": ["name": name, "path": name, "sha": sha],
                                               "commit": ["sha": nextSha(), "message": message]])
        }

        return json(404, ["message": "Not Found"])
    }
}

final class FakeGitHubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "api.github.com"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let body = request.httpBody ?? Self.read(request.httpBodyStream)
        let (status, headers, data) = FakeGitHub.handle(request, body: body)
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream?) -> Data? {
        guard let stream = stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
