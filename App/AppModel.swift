import CoreLocation
import FamilyControls
import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    @Published var selection = SharedStore.selection
    @Published var spot = SharedStore.spot
    @Published var schedule = SharedStore.schedule
    @Published var strictMode = SharedStore.strictMode
    @Published var allowSimulated = SharedStore.allowSimulatedLocation
    @Published private(set) var lockActive = SharedStore.lockActive
    @Published private(set) var unlockedUntil = SharedStore.unlockedUntil
    @Published private(set) var log = SharedStore.log
    @Published private(set) var authorized = false
    @Published private(set) var busy = false
    @Published var message: String?
    @Published var now = Date()

    private let location = LocationService()

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    var selectionSummary: String {
        let apps = selection.applicationTokens.count
        let cats = selection.categoryTokens.count
        let webs = selection.webDomainTokens.count
        if apps + cats + webs == 0 { return "선택 안 함" }
        return "앱 \(apps)개 · 카테고리 \(cats)개 · 웹사이트 \(webs)개"
    }

    var isUnlockedNow: Bool {
        guard let until = unlockedUntil else { return false }
        return until > now
    }

    var emergencyLeft: Int { SharedStore.emergencyLeftThisMonth }

    // MARK: - 새로고침

    func refresh() {
        let status = AuthorizationCenter.shared.authorizationStatus
        authorized = (status == .approved)
        if authorized {
            SharedStore.wasAuthorized = true
        } else if SharedStore.wasAuthorized {
            // 설정에서 스크린타임 권한을 꺼버린 경우
            SharedStore.wasAuthorized = false
            SharedStore.addLog(LogKind.authRevoked, "설정에서 스크린타임 권한이 꺼졌어요")
            message = "스크린타임 권한이 꺼져 있어요. 기록에 남았어요."
        }

        // 오늘 긴급 해제를 썼으면 앱을 다시 열어도 바로 다시 잠그지 않는다 (다음 시작 시각에 잠김)
        let usedEmergencyToday = SharedStore.emergencyDates.contains { Calendar.current.isDateInToday($0) }
        if SharedStore.schedule.enabled, !SharedStore.lockActive, !usedEmergencyToday, LockEngine.isNowInDailyWindow() {
            LockEngine.startLock(reason: "시간표 시간이에요")
        }
        LockEngine.reconcile()
        pull()
    }

    private func pull() {
        lockActive = SharedStore.lockActive
        unlockedUntil = SharedStore.unlockedUntil
        log = SharedStore.log
        spot = SharedStore.spot
        schedule = SharedStore.schedule
        selection = SharedStore.selection
        strictMode = SharedStore.strictMode
    }

    func tick(_ date: Date) {
        now = date
        if lockActive, let until = unlockedUntil, date >= until {
            LockEngine.relockAfterUnlock()
            pull()
        }
    }

    // MARK: - 권한

    func requestPermissions() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            let ns = error as NSError
            let kind: String
            if let fc = error as? FamilyControlsError {
                switch fc {
                case .restricted: kind = "restricted (기기 제한)"
                case .unavailable: kind = "unavailable"
                case .invalidAccountType: kind = "invalidAccountType (계정 종류)"
                case .invalidArgument: kind = "invalidArgument"
                case .authorizationConflict: kind = "authorizationConflict (다른 권한과 충돌)"
                case .authorizationCanceled: kind = "authorizationCanceled (취소함)"
                case .networkError: kind = "networkError (네트워크)"
                case .authenticationMethodUnavailable: kind = "authenticationMethodUnavailable (암호 없음)"
                @unknown default: kind = "unknown"
                }
            } else {
                kind = "other"
            }
            let status = AuthorizationCenter.shared.authorizationStatus
            message = """
            스크린타임 권한을 받지 못했어요.
            \(error.localizedDescription)

            [진단] \(kind) · \(ns.domain) \(ns.code) · 현재 상태: \(String(describing: status))
            """
        }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        refresh()
    }

    // MARK: - 설정 (잠금 중에는 바꿀 수 없음)

    private func guardUnlockedSettings() -> Bool {
        if lockActive {
            message = "잠금 중에는 설정을 바꿀 수 없어요."
            pull()
            return false
        }
        return true
    }

    func saveSelection(_ newValue: FamilyActivitySelection) {
        guard guardUnlockedSettings() else { return }
        SharedStore.selection = newValue
        selection = newValue
    }

    func registerSpotHere(radius: Double) async {
        guard guardUnlockedSettings() else { return }
        busy = true
        defer { busy = false }
        do {
            let loc = try await location.fetch()
            guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= SpotLock.maxAccuracyMeters else {
                message = "위치가 정확하지 않아요 (±\(Int(loc.horizontalAccuracy))m). 잠시 후 다시 해 주세요."
                return
            }
            let newSpot = StudySpot(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude, radius: radius)
            SharedStore.spot = newSpot
            spot = newSpot
            message = "지금 위치를 스카로 등록했어요 (오차 ±\(Int(loc.horizontalAccuracy))m)"
        } catch {
            message = describe(error)
        }
    }

    func setRadius(_ radius: Double) {
        guard guardUnlockedSettings(), var s = spot else { return }
        s.radius = radius
        SharedStore.spot = s
        spot = s
    }

    func saveSchedule(_ newValue: LockSchedule) {
        guard guardUnlockedSettings() else { return }
        SharedStore.schedule = newValue
        schedule = newValue
        do {
            try LockEngine.applyDailySchedule()
        } catch {
            message = "시간표를 등록하지 못했어요: \(error.localizedDescription)"
        }
        if newValue.enabled, LockEngine.isNowInDailyWindow(newValue), readyToLock() {
            LockEngine.startLock(reason: "시간표 시간이에요")
        }
        pull()
    }

    func setStrictMode(_ on: Bool) {
        guard guardUnlockedSettings() else { return }
        SharedStore.strictMode = on
        strictMode = on
    }

    func setAllowSimulated(_ on: Bool) {
        SharedStore.allowSimulatedLocation = on
        allowSimulated = on
    }

    // MARK: - 잠금

    private func readyToLock() -> Bool {
        guard authorized else { message = "먼저 스크린타임 권한을 허용해 주세요."; return false }
        guard hasSelection else { message = "잠글 앱을 먼저 골라 주세요."; return false }
        guard spot != nil else { message = "스카 위치를 먼저 등록해 주세요."; return false }
        return true
    }

    func startManualLock(hours: Int) {
        guard !lockActive, readyToLock() else { return }
        do {
            try LockEngine.scheduleOneShot(.manual, minutes: hours * 60)
            LockEngine.startLock(reason: "지금부터 \(hours)시간")
            message = "잠갔어요. 스카 밖이라는 게 확인돼야 열려요."
        } catch {
            message = "잠금 예약에 실패했어요: \(error.localizedDescription)"
        }
        pull()
    }

    /// 핵심: 스카 밖이라는 게 "증명"될 때만 연다. 증명 실패는 전부 잠김 유지.
    func tryUnlock() async {
        guard lockActive else { message = "지금은 잠금 시간이 아니에요."; return }
        guard !isUnlockedNow else { message = "이미 열려 있어요."; return }
        guard let spot else { message = "스카 위치가 없어요."; return }

        busy = true
        defer { busy = false }

        let loc: CLLocation
        do {
            loc = try await location.fetch()
        } catch {
            deny(describe(error))
            return
        }

        if loc.sourceInformation?.isSimulatedBySoftware == true, !SharedStore.allowSimulatedLocation {
            deny("가짜 위치가 감지됐어요.")
            return
        }
        if loc.horizontalAccuracy < 0 || loc.horizontalAccuracy > SpotLock.maxAccuracyMeters {
            deny("위치가 정확하지 않아요 (±\(Int(max(loc.horizontalAccuracy, 0)))m). 밖으로 조금 이동해서 다시 해 보세요.")
            return
        }
        if -loc.timestamp.timeIntervalSinceNow > SpotLock.maxLocationAgeSeconds {
            deny("위치 정보가 오래됐어요. 다시 시도해 주세요.")
            return
        }

        let center = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
        let distance = loc.distance(from: center)
        // 오차까지 감안해도 반경 밖이어야 연다 (애매하면 잠김)
        let safeDistance = distance - loc.horizontalAccuracy
        guard safeDistance > spot.radius else {
            deny("아직 스카 근처예요 (\(Int(distance))m, 오차 ±\(Int(loc.horizontalAccuracy))m). 반경 \(Int(spot.radius))m 밖에서 열 수 있어요.")
            return
        }

        do {
            try LockEngine.grantTemporaryUnlock(detail: "스카에서 \(Int(distance))m (±\(Int(loc.horizontalAccuracy))m)")
            message = "스카 밖이 확인됐어요. \(SpotLock.unlockMinutes)분 동안 열려요."
        } catch {
            deny("다시 잠글 예약을 못 해서 열지 않았어요: \(error.localizedDescription)")
        }
        pull()
    }

    private func deny(_ reason: String) {
        SharedStore.addLog(LogKind.denied, reason)
        message = reason
        pull()
    }

    func emergencyUnlock() {
        guard lockActive else { return }
        guard SharedStore.emergencyLeftThisMonth > 0 else {
            message = "이번 달 긴급 해제를 모두 썼어요."
            return
        }
        var dates = SharedStore.emergencyDates
        dates.append(Date())
        SharedStore.emergencyDates = dates
        LockEngine.endLock(reason: "긴급 해제 (이번 달 \(SharedStore.emergencyLeftThisMonth)번 남음)")
        SharedStore.addLog(LogKind.emergency, "이번 달 \(SharedStore.emergencyLeftThisMonth)번 남음")
        message = "긴급 해제했어요. 오늘 시간표는 다음 시작 시각에 다시 잠겨요."
        pull()
    }

    private func describe(_ error: Error) -> String {
        switch error {
        case LocationFailure.servicesOff:
            return "위치 서비스가 꺼져 있어요. 위치를 켜야 열 수 있어요."
        case LocationFailure.denied:
            return "위치 권한이 없어요. 위치를 허용해야 열 수 있어요."
        case LocationFailure.failed(let text):
            return "위치를 가져오지 못했어요: \(text)"
        default:
            return error.localizedDescription
        }
    }
}
