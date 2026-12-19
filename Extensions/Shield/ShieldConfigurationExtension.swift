import ManagedSettings
import ManagedSettingsUI
import UIKit

/// 잠긴 앱을 열었을 때 나오는 화면
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration()
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration()
    }

    private func makeConfiguration() -> ShieldConfiguration {
        let unlocks = SharedStore.unlocksToday
        let subtitle = unlocks > 0
            ? "스카 밖이라는 게 확인돼야 \(SpotLock.unlockMinutes)분 열려요.\n위치를 꺼도 열리지 않아요.\n오늘 해제 \(unlocks)번"
            : "스카 밖이라는 게 확인돼야 \(SpotLock.unlockMinutes)분 열려요.\n위치를 꺼도 열리지 않아요."
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1),
            icon: UIImage(systemName: "lock.fill"),
            title: ShieldConfiguration.Label(text: "지금은 잠겨 있어요", color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle, color: UIColor(white: 0.75, alpha: 1)),
            primaryButtonLabel: ShieldConfiguration.Label(text: "위치 확인 알림 받기", color: UIColor(red: 0.1, green: 0.07, blue: 0.02, alpha: 1)),
            primaryButtonBackgroundColor: UIColor(red: 0.95, green: 0.72, blue: 0.29, alpha: 1),
            secondaryButtonLabel: ShieldConfiguration.Label(text: "닫기", color: .white)
        )
    }
}
