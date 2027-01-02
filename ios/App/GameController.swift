import UIKit
import WebKit

/// Shows the game from files inside the app and gives it phone files and one reminder.
final class GameController: UIViewController {
    private(set) var web: WKWebView!
    private let scripts = WKUserContentController()
    private let tap = UIImpactFeedbackGenerator(style: .light)
    private var picked: CheckedContinuation<URL?, Never>?

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        let set = WKWebViewConfiguration()
        set.setURLSchemeHandler(GameFiles(), forURLScheme: GameFiles.scheme)
        set.userContentController = scripts
        set.mediaTypesRequiringUserActionForPlayback = []
        set.allowsInlineMediaPlayback = true
        scripts.addScriptMessageHandler(self, contentWorld: .page, name: "app")
        web = WKWebView(frame: .zero, configuration: set)
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = UIColor(named: "Night")
        web.scrollView.backgroundColor = UIColor(named: "Night")
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsLinkPreview = false
        view = web
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        load()
    }

    private func load() {
        web.load(URLRequest(url: GameFiles.home))
    }

    /// The game reads this state as it starts, so it is renewed before every load.
    private func prepare() async {
        let state: [String: Any] = ["file": LinkedFile.name, "remind": await Reminder.isOn(), "stash": Stash.read()]
        guard let file = Bundle.main.url(forResource: "bridge", withExtension: "js"),
              let bridge = try? String(contentsOf: file, encoding: .utf8),
              let data = try? JSONSerialization.data(withJSONObject: state) else { return }
        // The file ends with a function; this line calls it
        let code = bridge.trimmingCharacters(in: .whitespacesAndNewlines) + "(" + String(decoding: data, as: UTF8.self) + ");"
        scripts.removeAllUserScripts()
        scripts.addUserScript(WKUserScript(source: code, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func refreshReminder() {
        Task {
            let on = await Reminder.isOn()
            guard isViewLoaded else { return }
            _ = try? await web.evaluateJavaScript("window.appRemind&&appRemind(\(on));true")
        }
    }

    // MARK: Phone files

    private func temporary(_ name: String, _ data: Data) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent((name as NSString).lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file)
            return file
        } catch {
            return nil
        }
    }

    /// Asks for a place in Files and remembers it. Returns the file's name, or nothing when the player cancels.
    private func linkFile(_ name: String) async -> String {
        guard picked == nil, presentedViewController == nil, let file = temporary(name, Data()) else { return "" }
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: false)
        picker.delegate = self
        let url = await withCheckedContinuation { next in
            picked = next
            present(picker, animated: true)
        }
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        guard let url, LinkedFile.link(url) else { return "" }
        return LinkedFile.name
    }

    /// The share sheet: Save to Files, Save Image, AirDrop or a chat.
    private func saveCopy(_ name: String, _ data: Data) async -> Bool {
        guard presentedViewController == nil, let file = temporary(name, data) else { return false }
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        // An iPad shows the sheet as a bubble, which needs a place to point at
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        return await withCheckedContinuation { next in
            var open = true
            sheet.completionWithItemsHandler = { activity, ok, _, _ in
                // A cancelled activity returns to the sheet, which then reports again as it closes
                guard open, ok || activity == nil else { return }
                open = false
                next.resume(returning: ok)
            }
            present(sheet, animated: true)
        }
    }

    private func answer(_ name: String, _ args: [String: Any]) async -> Any? {
        switch name {
        case "tap":
            tap.impactOccurred()
        case "link":
            return await linkFile(args["name"] as? String ?? "pixel-hospital-save.txt")
        case "write":
            return LinkedFile.write(args["text"] as? String ?? "")
        case "unlink":
            LinkedFile.forget()
        case "copy":
            guard let text = args["data"] as? String, let data = Data(base64Encoded: text) else { return false }
            return await saveCopy(args["name"] as? String ?? "pixel-hospital.txt", data)
        case "remind":
            return await Reminder.set(args["on"] as? Bool ?? false, title: args["title"] as? String ?? "", text: args["text"] as? String ?? "")
        case "stash":
            return Stash.write(args["all"] as? [String: String] ?? [:])
        default:
            break
        }
        return true
    }
}

extension GameController: WKScriptMessageHandlerWithReply {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any], let name = body["name"] as? String else {
            return replyHandler(nil, "Unknown message")
        }
        // Saving may still be running as the player leaves the app
        var work = UIBackgroundTaskIdentifier.invalid
        let finish = {
            UIApplication.shared.endBackgroundTask(work)
            work = .invalid
        }
        work = UIApplication.shared.beginBackgroundTask(withName: name, expirationHandler: finish)
        Task {
            replyHandler(await answer(name, body["args"] as? [String: Any] ?? [:]), nil)
            finish()
        }
    }
}

extension GameController: WKNavigationDelegate {
    /// Only the game itself may open here.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard action.request.url?.scheme == GameFiles.scheme else { return decisionHandler(.cancel) }
        Task {
            await prepare()
            decisionHandler(.allow)
        }
    }

    /// iOS can stop the page to free memory. The game saves often, so it simply starts again.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }
}

extension GameController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        picked?.resume(returning: urls.first)
        picked = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        picked?.resume(returning: nil)
        picked = nil
    }
}
