import DeviceActivity
import Foundation
import ManagedSettings

/// 앱과 확장 프로그램이 함께 쓰는 상수
enum SpotLock {
    /// App Group ID. project.yml의 APP_GROUP_ID가 각 타깃 Info.plist의 SpotLockAppGroup 키로 들어간다.
    static var appGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "SpotLockAppGroup") as? String) ?? "group.com.example.spotlock"
    }

    /// 등록한 장소 밖임을 인증했을 때 열어 주는 시간(분)
    static let unlockMinutes = 60
    /// 한 달에 쓸 수 있는 긴급 해제 횟수
    static let emergencyPerMonth = 100
    /// 긴급 해제를 누르고 실제로 열리기까지 기다리는 시간(초)
    static let emergencyWaitSeconds = 30
    /// 이보다 부정확한 위치(미터)는 믿지 않는다 (실패하면 잠김 유지)
    static let maxAccuracyMeters: Double = 150
    /// 이보다 오래된 위치(초)는 믿지 않는다
    static let maxLocationAgeSeconds: Double = 60
    /// 잠긴 앱 화면에서 인증 버튼을 누른 뒤, 이 시간(초) 안에 SpotLock을 열면 바로 인증을 시작한다
    static let verifyRequestWindowSeconds: Double = 300
}

extension ManagedSettingsStore.Name {
    static let spotlock = Self("spotlock")
}

extension DeviceActivityName {
    /// 1시간 해제 후 다시 잠그는 타이머
    static let relock = Self("spotlock.relock")
    /// 예전 버전의 시간표·수동 잠금 (이전 설치에서 남은 감시를 끄는 데만 쓴다)
    static let legacyDaily = Self("spotlock.daily")
    static let legacyManual = Self("spotlock.manual")
}
