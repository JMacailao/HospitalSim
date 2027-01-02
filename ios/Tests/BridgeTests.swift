import WebKit
import XCTest
@testable import HospitalTycoon

/// Runs inside the app, against the real game.
@MainActor
final class BridgeTests: XCTestCase {
    private var web: WKWebView!

    override func setUp() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        web = try XCTUnwrap(scene.windows.compactMap { $0.rootViewController as? GameController }.first).web
        try await ready()
    }

    private func ready() async throws {
        for _ in 0..<120 {
            if (try? await js("return !!window.appDone && !!document.querySelector('#introBox button')") as? Bool) == true { return }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        XCTFail("The game did not start")
    }

    private func js(_ code: String, _ args: [String: Any] = [:]) async throws -> Any? {
        try await web.callAsyncJavaScript(code, arguments: args, in: nil, contentWorld: .page)
    }

    func testGameUsesTheWholeScreenAndStorage() async throws {
        let view = try await js("return document.querySelector('meta[name=viewport]').content") as? String
        XCTAssertTrue(view?.contains("viewport-fit=cover") == true)
        let kept = try await js("localStorage.setItem('test', 'yes'); const v = localStorage.getItem('test'); localStorage.removeItem('test'); return v") as? String
        XCTAssertEqual(kept, "yes")
        let online = try await js("return !!window.AndroidApp && location.href") as? String
        XCTAssertEqual(online, GameFiles.home.absoluteString)
    }

    func testLinkedFileKeepsTheNewestProgress() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("save test.txt")
        try Data("a much longer old save".utf8).write(to: file)
        defer { LinkedFile.forget() }
        XCTAssertTrue(LinkedFile.link(file))
        XCTAssertEqual(LinkedFile.name, "save test.txt")
        let ok = try await js("return await AndroidApp.writeLinked(text)", ["text": "bagong save \u{20B1}"]) as? Bool
        XCTAssertEqual(ok, true)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "bagong save \u{20B1}")
        LinkedFile.forget()
        let gone = try await js("return await AndroidApp.writeLinked('x')") as? Bool
        XCTAssertEqual(gone, false)
    }

    func testSavesReturnWhenWebStorageIsCleared() async throws {
        let before = Stash.read()
        defer { _ = Stash.write(before) }
        XCTAssertTrue(Stash.write(["stash-test": "\"quoted\" \u{2028} </script>"]))
        // The game saves again as the page closes, so block that before clearing
        _ = try await js("Storage.prototype.setItem = () => {}; localStorage.clear(); window.old = 1")
        web.reload()
        for _ in 0..<60 {
            try await Task.sleep(nanoseconds: 500_000_000)
            if (try? await js("return !window.old") as? Bool) == true { break }
        }
        try await ready()
        let back = try await js("return localStorage.getItem('stash-test')") as? String
        XCTAssertEqual(back, "\"quoted\" \u{2028} </script>")
        _ = try await js("localStorage.removeItem('stash-test')")
    }

    func testReminderStaysOffUntilAllowed() async throws {
        let on = try await js("return AndroidApp.reminderOn()") as? Bool
        XCTAssertEqual(on, false)
    }
}
