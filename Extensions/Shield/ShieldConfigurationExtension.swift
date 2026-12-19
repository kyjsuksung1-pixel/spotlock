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
        let ink = UIColor(red: 0x15 / 255, green: 0x17 / 255, blue: 0x1C / 255, alpha: 1)
        let muted = UIColor(red: 0x5B / 255, green: 0x61 / 255, blue: 0x6E / 255, alpha: 1)
        let coral = UIColor(red: 0xEF / 255, green: 0x53 / 255, blue: 0x33 / 255, alpha: 1)
        let icon = UIImage(systemName: "lock.fill")?.withTintColor(coral, renderingMode: .alwaysOriginal)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialLight,
            backgroundColor: .white,
            icon: icon,
            title: ShieldConfiguration.Label(text: "SpotLock으로 잠겨 있어요", color: ink),
            subtitle: ShieldConfiguration.Label(text: "등록한 장소 밖이라는 걸 인증하면\n1시간 동안 열려요", color: muted),
            primaryButtonLabel: ShieldConfiguration.Label(text: "이 장소가 아님 인증하기", color: .white),
            primaryButtonBackgroundColor: ink,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "닫기", color: muted)
        )
    }
}
