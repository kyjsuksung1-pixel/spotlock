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
            // SpotLock이 열리면 바로 위치 인증을 시작하도록 표시해 둔다
            SharedStore.verifyRequestedAt = Date()
            let content = UNMutableNotificationContent()
            content.title = "눌러서 인증하기"
            content.body = "등록한 장소 밖이면 \(SpotLock.unlockMinutes / 60)시간 동안 열려요."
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
