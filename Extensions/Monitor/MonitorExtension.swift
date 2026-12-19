import DeviceActivity
import Foundation

/// 시스템이 정해진 시각에 깨워 주는 확장. 앱이 꺼져 있어도 동작한다.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity == .relock {
            LockEngine.relockFromTimer()
        }
    }
}
