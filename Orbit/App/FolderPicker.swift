import UIKit
import UniformTypeIdentifiers

/// Shows the system folder picker directly from UIKit.
///
/// SwiftUI's `.fileImporter` attached inside a sheet (like Settings) can stay on screen after
/// "Open" without ever reporting the folder. Presenting the picker ourselves, with a delegate
/// that stays alive, avoids that.
final class FolderPicker: NSObject, UIDocumentPickerDelegate {
    static let shared = FolderPicker()

    private var completion: ((URL?) -> Void)?

    /// Calls back on the main queue with the folder, or nil if the person cancelled.
    /// The callback waits for the picker to finish closing, so it's safe to show something new.
    func present(_ completion: @escaping (URL?) -> Void) {
        guard let top = Self.topViewController() else {
            completion(nil)
            return
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        self.completion = completion
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finish(with: urls.first, from: controller)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(with: nil, from: controller)
    }

    private func finish(with url: URL?, from controller: UIDocumentPickerViewController) {
        let done = completion
        completion = nil
        let deliver = { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { done?(url) } }
        if controller.presentingViewController != nil && !controller.isBeingDismissed {
            controller.dismiss(animated: true, completion: deliver)
        } else {
            deliver()
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
