import SwiftData
import SwiftUI

@main
struct FlowyApp: App {
    @UIApplicationDelegateAdaptor(NotificationDelegate.self) private var notificationDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, Locale(identifier: "ru_RU"))
        }
        .modelContainer(for: CareTask.self)
    }
}
