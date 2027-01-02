import Foundation
import WebKit

/// Files of the game come from the app itself. A fixed address keeps the saved hospital.
final class GameFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "hospital"
    static let home = URL(string: "hospital://game/index.html")!
    private static let types = ["html": "text/html; charset=utf-8", "png": "image/png"]

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let url = task.request.url ?? Self.home
        let name = url.lastPathComponent
        guard let type = Self.types[url.pathExtension],
              url.path == "/" + name,
              let file = Bundle.main.url(forResource: name, withExtension: nil),
              let data = try? Data(contentsOf: file),
              let reply = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                  "Content-Type": type, "Content-Length": String(data.count), "Cache-Control": "no-store",
              ])
        else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
        task.didReceive(reply)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// The file the player chose once; the game keeps writing its newest progress into it.
enum LinkedFile {
    private static var store: UserDefaults { .standard }

    static var name: String { store.string(forKey: "fileName") ?? "" }

    static func link(_ url: URL) -> Bool {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let mark = try? url.bookmarkData() else { return false }
        store.set(mark, forKey: "file")
        store.set(url.lastPathComponent, forKey: "fileName")
        return true
    }

    static func forget() {
        store.removeObject(forKey: "file")
        store.removeObject(forKey: "fileName")
    }

    static func write(_ text: String) -> Bool {
        var stale = false
        guard let mark = store.data(forKey: "file"),
              let url = try? URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &stale) else { return false }
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        if stale { _ = link(url) }
        // iCloud and other apps may be reading the file, so writing is coordinated
        var problem: NSError?
        var ok = false
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &problem) { place in
            ok = (try? Data(text.utf8).write(to: place)) != nil
        }
        return ok && problem == nil
    }
}

/// The app's own copy of the saves, in case iOS clears web storage. It is part of the phone's backup.
enum Stash {
    private static var file: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("saves.json")
    }

    static func read() -> [String: String] {
        guard let file, let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func write(_ all: [String: String]) -> Bool {
        guard let file, let data = try? JSONEncoder().encode(all) else { return false }
        return (try? data.write(to: file, options: .atomic)) != nil
    }
}
