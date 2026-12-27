import SwiftUI
import WebKit

/// Where the landing spots are in the window right now, and nothing for one that's behind the planet. It's on its own,
/// because it changes with every move of the planet, and only the spots need to know.
@MainActor
final class LandingPlaces: ObservableObject {
    @Published fileprivate(set) var at: [CGPoint?] = []
}

/// The living planet. It's a page (Resources/Game/planet.html, made in the Windows app's repository) in a web view: Orbit says
/// what to show, and the page draws it. Touches stay with Orbit: a finger on the planet turns it, and the places where a probe
/// can land are Orbit's own buttons. What a probe finds comes back here.
/// There's one page for the whole app, because it takes a moment to start.
@MainActor
final class PlanetStage: NSObject, ObservableObject {
    static let shared = PlanetStage()

    struct Landed: Equatable {
        let name: String
        let grew: Bool
        let asleep: Bool
    }

    /// The planet is there to look at.
    @Published private(set) var isDrawn = false
    /// This iPhone can't draw it.
    @Published private(set) var isBroken = false
    /// What a probe could land on right now. Empty when nobody is choosing.
    @Published private(set) var spots: [String] = []
    let places = LandingPlaces()
    @Published private(set) var isChoosing = false
    /// The kind of probe that's on its way.
    @Published private(set) var flying: String?
    @Published var landed: Landed?
    @Published private(set) var pictures: [String: UIImage] = [:]

    /// A spot was picked: the find, to be saved right away.
    var onPicked: ((JSONValue) -> Void)?
    var onNoRoom: (() -> Void)?

    private var web: WKWebView?
    private var isReady = false
    private var isPaused = false
    /// What's on the page now, and what's asked for.
    private var showing = ""
    private var word = ""
    private var wanted: String?
    private var drawing: [String: String] = [:]

    // MARK: What the app asks for

    /// Shows a planet. `from` makes it grow to its age in front of you.
    func show(_ planet: Sight, dark: Bool, from: Double? = nil) {
        let still = UIAccessibility.isReduceMotionEnabled || (Demo.isActive && Demo.name != "planet-live")
        var fields: [String: JSONValue] = ["word": .string(planet.word), "grown": .double(planet.grown), "finds": planet.findsJSON, "quiet": .bool(planet.quiet), "dark": .bool(dark), "still": .bool(still)]
        let plain = PlanetStage.json(fields)
        guard plain != showing else { return }
        showing = plain
        if let from = from { fields["from"] = .double(from) }
        if planet.word != word {
            word = planet.word
            isDrawn = false
            stop()
            landed = nil
        }
        let text = PlanetStage.json(fields)
        wanted = text
        if isReady { run("OrbitPlanet.show(\(text))") }
    }

    /// Lights up the places a probe can go to.
    func choose() {
        guard isReady, flying == nil else { return }
        landed = nil
        isChoosing = true
        run("OrbitPlanet.probe()")
    }

    func stop() {
        guard isChoosing else { return }
        isChoosing = false
        spots = []
        places.at = []
        run("OrbitPlanet.cancel()")
    }

    /// Flies to something that was found.
    func look(at kind: String) {
        run("OrbitPlanet.look(\(PlanetStage.json(["k": .string(kind)])).k)")
    }

    func back() { run("OrbitPlanet.back()") }

    /// Sends the probe to one of the spots.
    func pick(_ index: Int) { run("OrbitPlanet.tap(\(index))") }

    /// A finger holds the planet, or lets it go.
    fileprivate func grab(_ on: Bool) { run("OrbitPlanet.grab(\(on))") }

    /// The finger moved this far to the right.
    fileprivate func turn(by points: CGFloat) { run("OrbitPlanet.turn(\(Double(points)))") }

    /// The page that shows the planet now. While one fades out, the next can already be there.
    private var owner: UUID?

    func take(_ page: UUID) {
        owner = page
        pause(false)
    }

    func leave(_ page: UUID) {
        if owner == page { pause(true) }
    }

    /// It rests while it can't be seen.
    func pause(_ on: Bool) {
        guard on != isPaused else { return }
        isPaused = on
        run("OrbitPlanet.pause(\(on))")
    }

    /// Draws a small still picture of a planet, or a close one of something that was found on it. Each is drawn only once.
    func picture(_ planet: Sight, of find: GameFind? = nil) {
        let key = planet.key(of: find)
        guard pictures[key] == nil, drawing[key] == nil else { return }
        if let kept = PlanetStage.album(key).flatMap({ try? Data(contentsOf: $0) }).flatMap({ UIImage(data: $0) }) {
            pictures[key] = kept
            return
        }
        var fields: [String: JSONValue] = ["id": .string(key), "word": .string(planet.word), "grown": .double(planet.grown), "finds": planet.findsJSON, "quiet": .bool(planet.quiet), "size": .int(240)]
        if let find = find { fields["look"] = .string(find.k) }
        let text = PlanetStage.json(fields)
        drawing[key] = text
        if isReady { run("OrbitPlanet.picture(\(text))") }
    }

    /// Where a picture is kept, so it doesn't have to be drawn again the next time. iOS clears this when it needs the room.
    private static func album(_ key: String) -> URL? {
        guard !Demo.isActive, let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = caches.appendingPathComponent("planets-1", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Data(key.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "-")
        return folder.appendingPathComponent(String(name.suffix(200)) + ".png")
    }

    // MARK: The page

    /// Puts the page into a view. It moves along to a new one, and an old one only gets it back when nobody has it.
    fileprivate func attach(to box: UIView, isNew: Bool) {
        let page = web ?? make()
        guard page.superview !== box, isNew || page.superview == nil else { return }
        page.removeFromSuperview()
        page.frame = box.bounds
        page.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(page)
    }

    private func make() -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.userContentController.add(self, name: "orbit")
        setup.suppressesIncrementalRendering = true
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 340), configuration: setup)
        page.isOpaque = false
        page.backgroundColor = .clear
        page.scrollView.backgroundColor = .clear
        page.scrollView.isScrollEnabled = false
        page.scrollView.contentInsetAdjustmentBehavior = .never
        page.navigationDelegate = self
        page.allowsLinkPreview = false
        page.isUserInteractionEnabled = false
        page.accessibilityElementsHidden = true
        web = page
        load()
        return page
    }

    private func load() {
        guard let url = Bundle.main.url(forResource: "planet", withExtension: "html") else {
            isBroken = true
            return
        }
        isReady = false
        web?.loadFileURL(url, allowingReadAccessTo: url)
    }

    private func run(_ script: String) {
        guard isReady else { return }
        web?.evaluateJavaScript(script, completionHandler: nil)
    }

    private static func json(_ value: [String: JSONValue]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// What a planet looks like: the same things always draw the same one.
    struct Sight: Equatable {
        let word: String
        let grown: Double
        let finds: [GameFind]
        let quiet: Bool

        init(_ planet: GamePlanet) {
            word = planet.word
            grown = planet.grown
            finds = planet.finds
            quiet = planet.quiet
        }

        private init(word: String) {
            self.word = word
            grown = 0
            finds = []
            quiet = false
        }

        /// The cloud of dust that's there before the first goal.
        static let dust = Sight(word: "orbit#first")

        func key(of find: GameFind? = nil) -> String {
            if let find = find { return "\(word)|\(Int(grown / 10))|\(find.k)\(find.n)" }
            return "\(word)|\(Int(grown.rounded()))|\(finds.reduce(0) { $0 + $1.n })\(quiet ? "|q" : "")"
        }

        fileprivate var findsJSON: JSONValue {
            (try? JSONEncoder().encode(finds)).flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) } ?? .array([])
        }
    }
}

extension PlanetStage: WKScriptMessageHandler, WKNavigationDelegate {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "ready":
            isReady = true
            run("OrbitPlanet.native()")
            if let text = wanted { run("OrbitPlanet.show(\(text))") }
            if isPaused { run("OrbitPlanet.pause(true)") }
            for text in drawing.values { run("OrbitPlanet.picture(\(text))") }
        case "failed":
            isBroken = true
        case "drawn":
            isDrawn = true
        case "places":
            places.at = (body["at"] as? [Any] ?? []).map { (place: Any) -> CGPoint? in
                guard let place = place as? [Double], place.count == 2 else { return nil }
                return CGPoint(x: place[0], y: place[1])
            }
        case "spots":
            spots = body["labels"] as? [String] ?? []
            places.at = []
            if spots.isEmpty {
                isChoosing = false
                onNoRoom?()
            }
        case "picked":
            isChoosing = false
            spots = []
            places.at = []
            flying = body["craft"] as? String ?? "Your probe"
            guard let find = body["find"], let data = try? JSONSerialization.data(withJSONObject: find),
                  let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return }
            onPicked?(value)
        case "landed":
            landed = Landed(name: body["name"] as? String ?? "Something new", grew: body["grew"] as? Bool ?? false, asleep: body["asleep"] as? Bool ?? false)
        case "free":
            flying = nil
        case "picture":
            guard let id = body["id"] as? String else { return }
            drawing[id] = nil
            if let text = body["data"] as? String, let comma = text.firstIndex(of: ","), let data = Data(base64Encoded: String(text[text.index(after: comma)...])) {
                pictures[id] = UIImage(data: data)
                if let place = PlanetStage.album(id) { try? data.write(to: place) }
            }
        default:
            break
        }
    }

    /// iOS closes the page of an app that's been away for long. Then it starts again.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isDrawn = false
        isChoosing = false
        spots = []
        places.at = []
        flying = nil
        load()
    }
}

/// The place where the planet shows. Moving a finger sideways turns it, and up or down scrolls the page as always.
final class PlanetBox: UIView, UIGestureRecognizerDelegate {
    private let pan = UIPanGestureRecognizer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
        pan.addTarget(self, action: #selector(turned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        addGestureRecognizer(pan)
    }

    required init?(coder: NSCoder) { fatalError("made in code only") }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        // The page around it asks here too, before it scrolls.
        guard gesture === pan else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }

    @objc private func turned() {
        switch pan.state {
        case .began:
            PlanetStage.shared.grab(true)
        case .changed:
            PlanetStage.shared.turn(by: pan.translation(in: self).x)
        case .ended, .cancelled, .failed:
            PlanetStage.shared.grab(false)
        default:
            break
        }
        pan.setTranslation(.zero, in: self)
    }
}

struct PlanetWindow: UIViewRepresentable {
    func makeUIView(context: Context) -> PlanetBox {
        let box = PlanetBox()
        PlanetStage.shared.attach(to: box, isNew: true)
        return box
    }

    func updateUIView(_ box: PlanetBox, context: Context) {
        PlanetStage.shared.attach(to: box, isNew: false)
    }
}

/// A planet as a small still picture.
struct PlanetPicture: View {
    let planet: GamePlanet
    let size: CGFloat
    /// Something that was found, seen from close by.
    var find: GameFind? = nil
    @ObservedObject private var stage = PlanetStage.shared

    var body: some View {
        let sight = PlanetStage.Sight(planet)
        Group {
            if let picture = stage.pictures[sight.key(of: find)] {
                Image(uiImage: picture).resizable().transition(.opacity)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .saturation(planet.quiet || planet.goal.isAsleep ? 0.35 : 1)
        .opacity(planet.goal.isAsleep ? 0.75 : 1)
        .animation(.easeOut(duration: 0.3), value: stage.pictures.count)
        .onAppear { stage.picture(sight, of: find) }
        .onChange(of: sight) { stage.picture($0, of: find) }
        .accessibilityHidden(true)
    }
}
