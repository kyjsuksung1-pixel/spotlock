import ManagedSettings
import UserNotifications

/// 잠금 화면의 버튼을 눌렀을 때
///
/// iOS는 이 화면에서 SpotLock 앱을 바로 여는 공식 방법을 주지 않는다.
/// 그래서 알림을 하나 보내고, 사용자가 그 알림을 누르면 SpotLock이 열린다.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler: completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler: completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler: completionHandler)
    }

    private func respond(to action: ShieldAction, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            let content = UNMutableNotificationContent()
            content.title = "SpotLock 열기"
            content.body = "여기를 눌러 위치를 확인하면, 스카 밖일 때 \(SpotLock.unlockMinutes)분 열려요."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "spotlock.unlockPrompt",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            UNUserNotificationCenter.current().add(request) { _ in
                completionHandler(.close)
            }
        case .secondaryButtonPressed:
            completionHandler(.close)
        @unknown default:
            completionHandler(.close)
        }
    }
}
