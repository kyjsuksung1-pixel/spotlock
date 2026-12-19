import DeviceActivity
import FamilyControls
import Foundation
import ManagedSettings

/// 앱 잠금(쉴드)을 실제로 걸고 푸는 곳
enum Shields {
    static let store = ManagedSettingsStore(named: .spotlock)

    static func apply() {
        let sel = SharedStore.selection
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.application.denyAppRemoval = SharedStore.strictMode ? true : nil
    }

    static func clear() {
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
        store.shield.webDomainCategories = nil
        store.application.denyAppRemoval = nil
    }
}

/// 잠금 규칙. 앱과 DeviceActivity 확장이 함께 쓴다.
///
/// 원칙: 잠금이 켜져 있으면 "기본 잠김". 등록한 모든 장소 밖이라는 게 증명될 때만 1시간 열린다.
/// 위치를 끄거나, 위치가 부정확하거나, 가짜 위치면 증명 실패 → 잠김 유지.
enum LockEngine {
    static func arm() {
        SharedStore.armed = true
        SharedStore.unlockedUntil = nil
        Shields.apply()
        SharedStore.addLog(LogKind.lockStarted)
    }

    static func disarm(reason: String) {
        SharedStore.armed = false
        SharedStore.unlockedUntil = nil
        Shields.clear()
        DeviceActivityCenter().stopMonitoring([.relock])
        SharedStore.addLog(LogKind.lockEnded, reason)
    }

    /// 해제 시간이 끝났거나 사용자가 직접 다시 잠글 때
    static func relock(reason: String) {
        guard SharedStore.armed else { return }
        SharedStore.unlockedUntil = nil
        DeviceActivityCenter().stopMonitoring([.relock])
        Shields.apply()
        SharedStore.addLog(LogKind.relocked, reason)
    }

    /// 확장의 타이머가 끝났을 때. 그 사이 새로 연 해제가 있으면 건드리지 않는다.
    static func relockFromTimer() {
        if let until = SharedStore.unlockedUntil, until.timeIntervalSinceNow > 60 { return }
        relock(reason: "\(SpotLock.unlockMinutes)분이 지났어요")
    }

    /// 앱이 열릴 때마다 호출. 확장이 늦게 깨어났더라도 여기서 바로잡는다.
    static func reconcile() {
        guard SharedStore.armed else { return }
        if let until = SharedStore.unlockedUntil {
            if Date() >= until { relock(reason: "\(SpotLock.unlockMinutes)분이 지났어요") }
        } else {
            Shields.apply()
        }
    }

    /// 장소 밖이 증명됐거나 긴급 해제가 끝났을 때
    static func grantTemporaryUnlock(kind: String, detail: String) throws {
        let minutes = SpotLock.unlockMinutes
        try scheduleOneShot(.relock, minutes: minutes)
        SharedStore.unlockedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        Shields.clear()
        SharedStore.addLog(kind, detail)
    }

    /// 예전 버전이 남긴 시간표·수동 잠금 감시를 끈다
    static func stopLegacyMonitoring() {
        DeviceActivityCenter().stopMonitoring([.legacyDaily, .legacyManual])
    }

    /// 지금부터 minutes분 뒤에 끝나는 일회성 구간을 감시한다 (끝나면 확장의 intervalDidEnd가 불린다)
    static func scheduleOneShot(_ name: DeviceActivityName, minutes: Int) throws {
        let cal = Calendar.current
        let start = Date()
        // DeviceActivity 구간은 최소 15분이어야 해서 약간 여유를 둔다
        let end = start.addingTimeInterval(TimeInterval(max(minutes, 15) * 60 + 30))
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents(parts, from: start),
            intervalEnd: cal.dateComponents(parts, from: end),
            repeats: false
        )
        let center = DeviceActivityCenter()
        center.stopMonitoring([name])
        try center.startMonitoring(name, during: schedule)
    }
}
