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
/// 원칙: 잠금 시간에는 "기본 잠김". 스카 밖이라는 게 증명될 때만 15분 열린다.
/// 위치를 끄거나, 위치가 부정확하거나, 가짜 위치면 증명 실패 → 잠김 유지.
enum LockEngine {
    static func startLock(reason: String) {
        SharedStore.lockActive = true
        SharedStore.unlockedUntil = nil
        Shields.apply()
        SharedStore.addLog(LogKind.lockStarted, reason)
    }

    static func endLock(reason: String) {
        SharedStore.lockActive = false
        SharedStore.unlockedUntil = nil
        Shields.clear()
        DeviceActivityCenter().stopMonitoring([.relock, .manual])
        SharedStore.addLog(LogKind.lockEnded, reason)
    }

    /// 15분 해제가 끝났을 때
    static func relockAfterUnlock() {
        guard SharedStore.lockActive else { return }
        SharedStore.unlockedUntil = nil
        Shields.apply()
        SharedStore.addLog(LogKind.relocked, "\(SpotLock.unlockMinutes)분이 지났어요")
    }

    /// 앱이 열릴 때마다 호출. 확장이 늦게 깨어났더라도 여기서 바로잡는다.
    static func reconcile() {
        guard SharedStore.lockActive else { return }
        if let until = SharedStore.unlockedUntil {
            if Date() >= until { relockAfterUnlock() }
        } else {
            Shields.apply()
        }
    }

    /// 스카 밖이 증명된 뒤 호출
    static func grantTemporaryUnlock(detail: String) throws {
        let minutes = SpotLock.unlockMinutes
        try scheduleOneShot(.relock, minutes: minutes)
        SharedStore.unlockedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        Shields.clear()
        SharedStore.addLog(LogKind.unlocked, detail)
    }

    // MARK: 일정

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

    /// 매일 반복되는 잠금 시간표를 등록한다
    static func applyDailySchedule() throws {
        let center = DeviceActivityCenter()
        center.stopMonitoring([.daily])
        let s = SharedStore.schedule
        guard s.enabled else { return }
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: s.startHour, minute: s.startMinute),
            intervalEnd: DateComponents(hour: s.endHour, minute: s.endMinute),
            repeats: true
        )
        try center.startMonitoring(.daily, during: schedule)
    }

    static func isNowInDailyWindow(_ s: LockSchedule = SharedStore.schedule, now: Date = Date()) -> Bool {
        guard s.enabled else { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let current = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let start = s.startHour * 60 + s.startMinute
        let end = s.endHour * 60 + s.endMinute
        if start == end { return false }
        if start < end { return current >= start && current < end }
        return current >= start || current < end // 자정을 넘기는 시간표
    }
}
