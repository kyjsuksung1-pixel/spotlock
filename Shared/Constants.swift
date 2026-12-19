import DeviceActivity
import Foundation
import ManagedSettings

/// 앱과 확장 프로그램이 함께 쓰는 상수
enum SpotLock {
    /// App Group ID. project.yml의 APP_GROUP_ID가 각 타깃 Info.plist의 SpotLockAppGroup 키로 들어간다.
    static var appGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "SpotLockAppGroup") as? String) ?? "group.com.example.spotlock"
    }

    /// 스카 밖임을 증명했을 때 열어 주는 시간(분)
    static let unlockMinutes = 15
    /// 한 달에 쓸 수 있는 긴급 해제 횟수
    static let emergencyPerMonth = 3
    /// 이보다 부정확한 위치(미터)는 믿지 않는다 (실패하면 잠김 유지)
    static let maxAccuracyMeters: Double = 150
    /// 이보다 오래된 위치(초)는 믿지 않는다
    static let maxLocationAgeSeconds: Double = 60
}

extension ManagedSettingsStore.Name {
    static let spotlock = Self("spotlock")
}

extension DeviceActivityName {
    /// 매일 반복되는 잠금 시간표
    static let daily = Self("spotlock.daily")
    /// 15분 해제 후 다시 잠그는 타이머
    static let relock = Self("spotlock.relock")
    /// "지금부터 N시간 잠금"
    static let manual = Self("spotlock.manual")
}
