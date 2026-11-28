import DriveArbitration
import UserNotifications

@MainActor
final class ProtectionNoticeQueue {
    private var pending: [ProtectionNotice] = []
    private let deliver: (ProtectionNotice) async -> Void

    init(deliver: @escaping (ProtectionNotice) async -> Void) {
        self.deliver = deliver
    }

    func post(_ notice: ProtectionNotice) {
        pending.append(notice)
        guard pending.count == 1 else { return }
        Task {
            // Keep the current notice in the queue while authorization or submission is pending.
            while let next = pending.first {
                await deliver(next)
                pending.removeFirst()
            }
        }
    }
}

final class ProtectionNotifications: NSObject, UNUserNotificationCenterDelegate {
    func deliver(_ notice: ProtectionNotice) async {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            guard (try? await center.requestAuthorization(options: [.alert])) == true else { return }
        case .authorized, .provisional:
            break
        default:
            return
        }
        let content = UNMutableNotificationContent()
        switch notice {
        case let .changed(name, enabled):
            content.title = enabled ? "Protection enabled" : "Protection disabled"
            content.body = name
        case let .restored(names):
            content.title = "Protection restored"
            content.body = names.joined(separator: ", ")
        }
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
