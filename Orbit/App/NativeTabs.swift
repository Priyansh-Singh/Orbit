import SwiftUI
import UIKit

/// The system's tab bar, with the brain dump as the round button beside it.
@available(iOS 26.0, *)
struct NativeTabs: UIViewControllerRepresentable {
    @ObservedObject var nav: Navigator
    /// A tab's screen with everything it needs: it's shown outside this view tree.
    let screen: (MainTab) -> AnyView

    func makeCoordinator() -> Coordinator { Coordinator(nav) }

    func makeUIViewController(context: Context) -> TabsController {
        let controller = TabsController()
        controller.delegate = context.coordinator
        controller.build(first: nav.tab, screen: screen)
        return controller
    }

    func updateUIViewController(_ controller: TabsController, context: Context) {
        controller.show(nav.tab)
    }

    @MainActor
    final class Coordinator: NSObject, UITabBarControllerDelegate {
        private let nav: Navigator
        init(_ nav: Navigator) { self.nav = nav }

        /// The brain dump covers the screen, so its button never becomes the selected tab.
        func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
            guard tab is UISearchTab else { return true }
            Haptics.soft()
            nav.showPlanner = true
            return false
        }

        func tabBarController(_ controller: UITabBarController, didSelectTab tab: UITab, previousTab: UITab?) {
            guard let button = MainTab(rawValue: tab.identifier) else { return }
            (controller as? TabsController)?.paint()
            let here = nav.tab.button == button
            // Tapping the tab you're on goes back to its first page.
            if here && nav.settings == nav.tab {
                nav.settings = nil
                return
            }
            // Back to the side of the Planet tab that was open. Tapping it again shows the planet.
            let picked: MainTab = button == .planet && nav.showsProgress && !here ? .progress : button
            guard picked != nav.tab else { return }
            Haptics.selection()
            withAnimation(here ? .easeInOut(duration: 0.25) : nil) { nav.tab = picked }
        }
    }
}

@available(iOS 26.0, *)
final class TabsController: UITabBarController {
    private var painted = ""

    func build(first: MainTab, screen: @escaping (MainTab) -> AnyView) {
        view.backgroundColor = UIColor(Theme.background)
        tabBar.tintColor = UIColor(Theme.text)
        let planner = UISearchTab { _ in UIViewController() }
        planner.title = ""
        planner.image = TabGlyph.planner()
        planner.accessibilityLabel = "Brain dump"
        planner.automaticallyActivatesSearch = false
        tabs = MainTab.allCases.filter { $0.button == $0 }.map { tab in
            let item = UITab(title: "", image: TabGlyph.image(tab, selected: false, style: traitCollection.userInterfaceStyle), identifier: tab.rawValue) { _ in
                let page = UIHostingController(rootView: screen(tab))
                page.view.backgroundColor = UIColor(Theme.background)
                return page
            }
            item.accessibilityLabel = tab.spoken
            return item
        } + [planner]
        show(first)
        paint()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: TabsController, _: UITraitCollection) in controller.paint() }
        // The calendar shows today's number.
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.paint() }
        }
    }

    func show(_ tab: MainTab) {
        guard selectedTab?.identifier != tab.button.rawValue, let item = self.tab(forIdentifier: tab.button.rawValue) else { return }
        selectedTab = item
        paint()
    }

    /// Draws the icons for the mode that's on, the selected one filled, when something about them changed.
    func paint() {
        let style = traitCollection.userInterfaceStyle
        let now = "\(style.rawValue) \(Calendar.current.component(.day, from: Date())) \(selectedTab?.identifier ?? "")"
        guard now != painted else { return }
        painted = now
        for item in tabs {
            guard let tab = MainTab(rawValue: item.identifier) else { continue }
            item.image = TabGlyph.image(tab, selected: item.identifier == selectedTab?.identifier, style: style)
        }
    }
}

extension MainTab {
    /// The button in the system's bar that leads here.
    var button: MainTab { self == .progress ? .planet : self }

    /// What VoiceOver says for the icon.
    var spoken: String {
        switch self {
        case .lists: return "To-do lists"
        case .day: return "Plan"
        case .focus: return "Focus"
        case .planet: return "Planet"
        case .progress: return "Progress"
        }
    }
}

/// The tab bar's icons as pictures, in the size and weight of the drawn ones in BottomBar.
@MainActor
enum TabGlyph {
    private nonisolated static let side: CGFloat = 28

    static func image(_ tab: MainTab, selected: Bool, style: UIUserInterfaceStyle) -> UIImage {
        let traits = UITraitCollection(userInterfaceStyle: style)
        func color(_ color: Color) -> UIColor { UIColor(color).resolvedColor(with: traits) }
        let ink = color(selected ? Theme.ink : Theme.secondaryText)
        let picture = draw(CGSize(width: side, height: side)) { context in
            switch tab {
            case .lists: symbol(selected ? "checkmark.square.fill" : "checkmark.square", 24, ink)
            case .progress: symbol(selected ? "chart.bar.fill" : "chart.bar", 22, ink)
            case .day: calendar(ink: ink, on: selected ? color(Theme.onInk) : nil)
            case .focus:
                ring(context, from: 0, to: 1, color(Theme.pillStrong))
                ring(context, from: 0, to: 0.62, ink)
            case .planet: PlanetGlyph.draw(in: context, side: side, ink: ink.cgColor, filled: selected)
            }
        }
        picture.accessibilityLabel = tab.spoken
        return picture
    }

    /// The orb that opens the brain dump.
    static func planner() -> UIImage {
        let size: CGFloat = 44
        let picture = draw(CGSize(width: size, height: size)) { context in
            let colors = [0xEDE7FF, 0xA58EFA, 0x6A4FE0].map { UIColor(Color(hex: UInt32($0))).cgColor } as CFArray
            context.addEllipse(in: CGRect(x: 0, y: 0, width: size, height: size))
            context.clip()
            if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) {
                let light = CGPoint(x: size * 0.36, y: size * 0.3)
                context.drawRadialGradient(glow, startCenter: light, startRadius: 0, endCenter: light, endRadius: size * 0.72, options: .drawsAfterEndLocation)
            }
            symbol("sparkles", 19, .white, in: size)
        }
        picture.accessibilityLabel = "Brain dump"
        return picture
    }

    private static func draw(_ size: CGSize, _ body: (CGContext) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { body($0.cgContext) }.withRenderingMode(.alwaysOriginal)
    }

    private static func symbol(_ name: String, _ points: CGFloat, _ color: UIColor, in side: CGFloat = side) {
        let shape = UIImage.SymbolConfiguration(pointSize: points, weight: .regular)
        guard let image = UIImage(systemName: name, withConfiguration: shape)?.withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        image.draw(at: CGPoint(x: (side - image.size.width) / 2, y: (side - image.size.height) / 2))
    }

    private static func ring(_ context: CGContext, from: CGFloat, to: CGFloat, _ color: UIColor) {
        let start = -CGFloat.pi / 2
        let path = UIBezierPath(arcCenter: CGPoint(x: side / 2, y: side / 2), radius: 11.5, startAngle: start + from * 2 * .pi, endAngle: start + to * 2 * .pi, clockwise: true)
        path.lineWidth = 4
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }

    /// A calendar page with today's number. Filled when it's selected, with `on` for what's written on it.
    private static func calendar(ink: UIColor, on: UIColor?) {
        let box = CGRect(x: 1.6, y: 1.6, width: side - 3.2, height: side - 3.2)
        let page = UIBezierPath(roundedRect: box, cornerRadius: 6)
        page.lineWidth = 2.2
        ink.setStroke()
        page.stroke()
        if on != nil {
            ink.setFill()
            page.fill()
        }
        (on ?? ink).setFill()
        UIBezierPath(rect: CGRect(x: box.minX, y: 8.2, width: box.width, height: 2)).fill()
        let day = "\(Calendar.current.component(.day, from: Date()))" as NSString
        let look: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12, weight: .bold), .foregroundColor: on ?? ink]
        let size = day.size(withAttributes: look)
        day.draw(at: CGPoint(x: (side - size.width) / 2, y: 18.3 - size.height / 2), withAttributes: look)
    }
}
