import UIKit
import UserNotifications

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let game = GameController()

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = game
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        Reminder.stop()
        game.refreshReminder()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        Reminder.start()
    }
}

/// One message, eight hours after the player left: the hospital's coins are full.
enum Reminder {
    static let full: TimeInterval = 8 * 60 * 60
    private static let id = "coins"
    private static var center: UNUserNotificationCenter { .current() }
    private static var store: UserDefaults { .standard }

    static func isOn() async -> Bool {
        guard store.bool(forKey: "remind") else { return false }
        return await center.notificationSettings().authorizationStatus == .authorized
    }

    static func set(_ on: Bool, title: String, text: String) async -> Bool {
        store.set(title, forKey: "title")
        store.set(text, forKey: "text")
        var allowed = false
        if on { allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
        store.set(allowed, forKey: "remind")
        return allowed
    }

    static func start() {
        guard store.bool(forKey: "remind") else { return }
        let note = UNMutableNotificationContent()
        note.title = store.string(forKey: "title") ?? "Your coins are ready!"
        note.body = store.string(forKey: "text") ?? "Open the hospital to claim them."
        note.sound = .default
        let later = UNTimeIntervalNotificationTrigger(timeInterval: full, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: note, trigger: later))
    }

    static func stop() {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
