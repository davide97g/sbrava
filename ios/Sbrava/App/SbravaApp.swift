import SwiftUI
import SwiftData
import UserNotifications

@main
struct SbravaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    let container: ModelContainer = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        do { return try ModelContainer(for: Activity.self) }
        catch { fatalError("SwiftData store failed: \(error)") }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Palette.lime)
                .onAppear {
                    RecordingSession.shared.modelContext = container.mainContext
                    RecordingSession.shared.recoverIfNeeded()
                    MatchingService.shared.retryPending(in: container.mainContext)
                    // `-seedDemo YES` launch argument: fill the profile with mock history.
                    if UserDefaults.standard.bool(forKey: "seedDemo") { DemoData.seed(into: container.mainContext) }
                }
        }
        .modelContainer(container)
        .onChange(of: phase) { _, p in
            switch p {
            case .active: AutoDetectCoordinator.shared.appBecameActive()
            case .background: AutoDetectCoordinator.shared.appEnteredBackground()
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Notifications.registerCategories()
        // Relaunched by iOS for a significant location change: the engine must exist and
        // re-arm monitoring right away, before any UI is built.
        MainActor.assumeIsolated {
            AutoDetectCoordinator.shared.activate()
        }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run {
            switch response.actionIdentifier {
            case Notifications.confirmAction: RecordingSession.shared.confirm()
            case Notifications.discardAction: AutoDetectCoordinator.shared.userRejected()
            default: break
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
