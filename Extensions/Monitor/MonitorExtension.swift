import DeviceActivity
import Foundation

/// 시스템이 정해진 시각에 깨워 주는 확장. 앱이 꺼져 있어도 동작한다.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if activity == .daily {
            LockEngine.startLock(reason: "시간표 시작")
        }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        if activity == .daily {
            LockEngine.endLock(reason: "시간표 끝")
        } else if activity == .manual {
            LockEngine.endLock(reason: "정한 잠금 시간이 끝났어요")
        } else if activity == .relock {
            LockEngine.relockAfterUnlock()
        }
    }
}
