import Foundation
import UserNotifications

enum Notifications {
    static let autoStartCategory = "AUTO_START"
    static let confirmAction = "CONFIRM"
    static let discardAction = "DISCARD"

    static func registerCategories() {
        let confirm = UNNotificationAction(identifier: confirmAction, title: "Sì, continua", options: [])
        let discard = UNNotificationAction(identifier: discardAction, title: "No, scarta", options: [.destructive])
        let cat = UNNotificationCategory(identifier: autoStartCategory, actions: [confirm, discard],
                                         intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func autoStarted(sport: Sport, at start: Date) {
        let c = UNMutableNotificationContent()
        c.title = "\(sport.label) rilevata"
        c.body = "Sto registrando dalle \(start.formatted(date: .omitted, time: .shortened)). È un'attività?"
        c.categoryIdentifier = autoStartCategory
        c.sound = .default
        c.interruptionLevel = .timeSensitive
        post(c, id: "auto-start")
    }

    static func autoStopped(activity: Activity, afterMinutes: Int) {
        let c = UNMutableNotificationContent()
        c.title = "\(activity.title) salvata"
        c.body = "\(Format.km(activity.distance)) km in \(Format.duration(activity.movingTime)). Chiusa dopo \(afterMinutes) min da fermo."
        c.sound = .default
        post(c, id: "auto-stop")
    }

    private static func post(_ c: UNNotificationContent, id: String) {
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }
}
