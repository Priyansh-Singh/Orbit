import Foundation

/// A stand-in for Google's Gemini API, for the logic tests and the simulator screenshots.
/// The real app never talks to it.
enum FakeGemini {
    static let key = "fake-gemini-key"

    /// What it does with the next requests, one entry each: a status code, or 200 for a proper answer. Empty means 200.
    static var script: [Int] = []
    /// Models that answer 404, as retired ones do.
    static var retired: Set<String> = []
    /// Replaces the model's own words.
    static var says: String?
    /// How long an answer takes, in seconds.
    static var delay: Double = 0
    private(set) static var asked: [(model: String, body: [String: Any])] = []

    static func reset() {
        script = []
        retired = []
        says = nil
        delay = 0
        asked = []
    }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FakeGeminiProtocol.self] + (config.protocolClasses ?? [])
        return URLSession(configuration: config)
    }

    fileprivate static func respond(_ request: URLRequest, body: Data?) -> (Int, Data) {
        func json(_ status: Int, _ object: Any) -> (Int, Data) {
            (status, (try? JSONSerialization.data(withJSONObject: object)) ?? Data())
        }
        func error(_ status: Int, _ code: String, _ message: String, reason: String? = nil) -> (Int, Data) {
            let details: [[String: Any]] = reason.map { [["@type": "type.googleapis.com/google.rpc.ErrorInfo", "reason": $0, "domain": "googleapis.com"]] } ?? []
            return json(status, ["error": ["code": status, "message": message, "status": code, "details": details] as [String: Any]])
        }
        guard request.value(forHTTPHeaderField: "x-goog-api-key") == key else {
            return error(400, "INVALID_ARGUMENT", "API key not valid. Please pass a valid API key.", reason: "API_KEY_INVALID")
        }
        let path = request.url?.lastPathComponent ?? ""
        if path == "models" {
            return json(200, ["models": ["gemini-9.1-flash", "gemini-9.2-pro", "gemini-9.0-flash", "gemini-9.5-flash-image"].map {
                ["name": "models/" + $0, "supportedGenerationMethods": ["generateContent"]] as [String: Any]
            }])
        }
        let model = path.replacingOccurrences(of: ":generateContent", with: "")
        let sent = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        asked.append((model, sent))
        if retired.contains(model) { return error(404, "NOT_FOUND", "This model is no longer available.") }
        switch script.isEmpty ? 200 : script.removeFirst() {
        case 200: break
        case 400: return error(400, "INVALID_ARGUMENT", "Request contains an invalid argument.")
        case 412: return error(400, "FAILED_PRECONDITION", "Gemini API free tier is not available in your country.")
        case 429: return error(429, "RESOURCE_EXHAUSTED", "You exceeded your current quota.")
        case let status: return error(status, "UNAVAILABLE", "The model is overloaded.")
        }
        let wantsSteps = String(data: body ?? Data(), encoding: .utf8)?.contains("Task: ") ?? false
        let text = says ?? (wantsSteps ? steps : plan())
        return json(200, ["candidates": [["content": ["role": "model", "parts": [["text": "Let me think.", "thought": true], ["text": text]]] as [String: Any], "finishReason": "STOP"] as [String: Any]]])
    }

    private static let steps = #"{"steps":[{"title":"Open your notes app","minutes":1},{"title":"Write down three questions","minutes":3},{"title":"Find the clinic's number","minutes":2},{"title":"Press call","minutes":5}]}"#

    private static func plan() -> String {
        let tomorrow = Day.key(Day.add(1, to: Date()))
        let today = Day.key(Date())
        return """
        {"tasks":[
        {"title":"Find your passport","emoji":"🛂","date":"\(today)","time":null,"part":"anytime","minutes":15,"priority":"high","steps":[{"title":"Check the desk drawer","minutes":2},{"title":"Check the travel bag","minutes":3},{"title":"Put it by the door","minutes":1}],"tags":["travel"]},
        {"title":"Pack for the trip","emoji":"🧳","date":"\(today)","time":null,"part":"evening","minutes":45,"priority":"medium","steps":[{"title":"Put the bag on the bed","minutes":2},{"title":"Lay out three outfits","minutes":10},{"title":"Pack chargers","minutes":3}],"tags":["Travel"]},
        {"title":"Call Mom","emoji":"📞","date":"\(tomorrow)","time":"17:00","part":"evening","minutes":20,"priority":"none","steps":[],"tags":["family"]},
        {"title":"Sort out the garage","emoji":"🧹","date":"\(tomorrow)","time":null,"part":"anytime","minutes":60,"priority":"low","steps":[{"title":"Clear one shelf","minutes":15},{"title":"Fill one bin bag","minutes":10}],"tags":[]}
        ]}
        """
    }
}

final class FakeGeminiProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "generativelanguage.googleapis.com"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = request.httpBody ?? Self.read(request.httpBodyStream)
        let (status, data) = FakeGemini.respond(request, body: body)
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        if FakeGemini.delay > 0 { Thread.sleep(forTimeInterval: FakeGemini.delay) }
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
