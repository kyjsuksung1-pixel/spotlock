import CoreLocation
import FamilyControls
import Foundation
import SwiftUI
import UserNotifications

/// 인증에 실패했을 때 지도로 보여 줄 내용
struct Denial: Identifiable {
    let id = UUID()
    /// 가장 깊이 들어와 있는 장소
    let place: Place
    let user: CLLocationCoordinate2D
    let accuracy: Double
    let distance: Double
    /// 몇 m 더 가야 열리는지
    let needed: Int
    /// 원 밖으로 나가는 가장 가까운 지점
    let target: CLLocationCoordinate2D

    /// 원 밖까지 얼마나 왔는지 (0~1)
    var progress: Double {
        let outside = place.radius + accuracy
        guard outside > 0 else { return 0 }
        return min(1, max(0, distance / outside))
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var selection = SharedStore.selection
    @Published private(set) var places = SharedStore.places
    @Published private(set) var strictMode = SharedStore.strictMode
    @Published private(set) var allowSimulated = SharedStore.allowSimulatedLocation
    @Published private(set) var armed = SharedStore.armed
    @Published private(set) var unlockedUntil = SharedStore.unlockedUntil
    @Published private(set) var log = SharedStore.log
    @Published private(set) var authorized = false
    @Published private(set) var busy = false
    @Published var message: String?
    @Published var denial: Denial?
    @Published private(set) var emergencyStartedAt: Date?
    @Published private(set) var now = Date()

    private let location = LocationService()

    init() {
        SharedStore.migrateIfNeeded()
        LockEngine.stopLegacyMonitoring()
        pull()
    }

    // MARK: - 상태

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    var isUnlockedNow: Bool {
        guard let until = unlockedUntil else { return false }
        return until > now
    }

    /// 잠금이 켜져 있고 지금 열려 있지 않다
    var isLocked: Bool { armed && !isUnlockedNow }

    /// 장소를 지우거나 줄이고, 앱을 빼는 것은 잠겨 있지 않을 때만 된다
    var canEditFreely: Bool { !isLocked }

    var emergencyLeft: Int { SharedStore.emergencyLeftThisMonth }

    /// 해제 시간 중 지나간 비율 (0~1)
    var unlockProgress: Double {
        guard let until = unlockedUntil else { return 0 }
        let total = Double(SpotLock.unlockMinutes * 60)
        let left = max(0, until.timeIntervalSince(now))
        return min(1, max(0, 1 - left / total))
    }

    var remainingText: String {
        guard let until = unlockedUntil else { return "" }
        let left = max(0, Int(until.timeIntervalSince(now)))
        return String(format: "%d:%02d", left / 60, left % 60)
    }

    var emergencySecondsLeft: Int {
        guard let start = emergencyStartedAt else { return 0 }
        return max(0, SpotLock.emergencyWaitSeconds - Int(now.timeIntervalSince(start)))
    }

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
        now = Date()
        LockEngine.reconcile()
        pull()

        // 잠긴 앱 화면에서 "이 장소가 아님 인증하기"를 누르고 들어왔으면 바로 인증한다
        if let requested = SharedStore.verifyRequestedAt {
            SharedStore.verifyRequestedAt = nil
            if -requested.timeIntervalSinceNow < SpotLock.verifyRequestWindowSeconds, isLocked {
                Task { await tryUnlock() }
            }
        }
    }

    private func pull() {
        selection = SharedStore.selection
        places = SharedStore.places
        strictMode = SharedStore.strictMode
        allowSimulated = SharedStore.allowSimulatedLocation
        armed = SharedStore.armed
        unlockedUntil = SharedStore.unlockedUntil
        log = SharedStore.log
    }

    func tick(_ date: Date) {
        now = date
        if armed, let until = unlockedUntil, date >= until {
            LockEngine.relock(reason: "\(SpotLock.unlockMinutes)분이 지났어요")
            pull()
        }
        if emergencyStartedAt != nil, emergencySecondsLeft == 0 {
            finishEmergency()
        }
    }

    // MARK: - 권한

    func requestPermissions() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            message = friendlyAuthError(error)
        }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        refresh()
    }

    private func friendlyAuthError(_ error: Error) -> String? {
        if let fc = error as? FamilyControlsError {
            switch fc {
            case .authorizationCanceled:
                return nil
            case .authorizationConflict:
                return "다른 앱이 스크린타임 권한을 쓰고 있어요.\n집중·앱 잠금 앱(예: 열품타)에서 권한을 끄거나 그 앱을 지운 뒤 다시 해 주세요."
            case .authenticationMethodUnavailable:
                return "기기 암호가 없어서 권한을 줄 수 없어요.\n설정 > Face ID(또는 Touch ID) 및 암호에서 암호를 켠 뒤 다시 해 주세요."
            case .restricted:
                return "이 기기에서는 스크린타임 권한을 줄 수 없게 제한돼 있어요."
            case .networkError:
                return "인터넷 연결을 확인하고 다시 해 주세요."
            default:
                break
            }
        }
        let ns = error as NSError
        return "스크린타임 권한을 받지 못했어요. (\(ns.domain) \(ns.code))"
    }

    // MARK: - 잠글 앱

    func saveSelection(_ newValue: FamilyActivitySelection) {
        if !canEditFreely {
            let old = selection
            let onlyAdded = newValue.applicationTokens.isSuperset(of: old.applicationTokens)
                && newValue.categoryTokens.isSuperset(of: old.categoryTokens)
                && newValue.webDomainTokens.isSuperset(of: old.webDomainTokens)
            guard onlyAdded else {
                message = "잠겨 있을 때는 앱을 뺄 수 없어요. 추가만 돼요."
                return
            }
        }
        SharedStore.selection = newValue
        if isLocked { Shields.apply() }
        pull()
    }

    // MARK: - 장소

    func savePlace(_ place: Place) -> Bool {
        var list = places
        if let i = list.firstIndex(where: { $0.id == place.id }) {
            if !canEditFreely, place.radius < list[i].radius || place.latitude != list[i].latitude || place.longitude != list[i].longitude {
                message = "잠겨 있을 때는 장소를 옮기거나 줄일 수 없어요."
                return false
            }
            list[i] = place
        } else {
            list.append(place)
        }
        SharedStore.places = list
        pull()
        return true
    }

    func deletePlace(_ place: Place) -> Bool {
        guard canEditFreely else {
            message = "잠겨 있을 때는 장소를 지울 수 없어요."
            return false
        }
        SharedStore.places = places.filter { $0.id != place.id }
        if armed, SharedStore.places.isEmpty {
            LockEngine.disarm(reason: "장소를 모두 지웠어요")
        }
        pull()
        return true
    }

    /// "지금 위치로" 등록할 때
    func currentLocationForRegistration() async -> CLLocation? {
        busy = true
        defer { busy = false }
        do {
            let loc = try await location.fetch()
            guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= SpotLock.maxAccuracyMeters else {
                message = "위치가 정확하지 않아요 (±\(Int(loc.horizontalAccuracy))m). 잠시 후 다시 해 주세요."
                return nil
            }
            return loc
        } catch {
            message = describe(error)
            return nil
        }
    }

    // MARK: - 설정

    func setStrictMode(_ on: Bool) {
        guard canEditFreely else {
            message = "잠겨 있을 때는 바꿀 수 없어요."
            return
        }
        SharedStore.strictMode = on
        pull()
    }

    func setAllowSimulated(_ on: Bool) {
        SharedStore.allowSimulatedLocation = on
        pull()
    }

    // MARK: - 잠금

    func startLock() {
        guard authorized else { message = "먼저 스크린타임 권한을 허용해 주세요."; return }
        guard !places.isEmpty else { message = "장소를 먼저 등록해 주세요."; return }
        guard hasSelection else { message = "잠글 앱을 먼저 골라 주세요."; return }
        LockEngine.arm()
        pull()
    }

    func relockNow() {
        LockEngine.relock(reason: "직접 다시 잠갔어요")
        pull()
    }

    /// 핵심: 모든 장소 밖이라는 게 "증명"될 때만 연다. 증명 실패는 전부 잠김 유지.
    func tryUnlock() async {
        guard armed, !isUnlockedNow, !busy else { return }
        guard !places.isEmpty else { message = "등록한 장소가 없어요."; return }

        busy = true
        defer { busy = false }

        let loc: CLLocation
        do {
            loc = try await location.fetch()
        } catch {
            fail(describe(error))
            return
        }

        if loc.sourceInformation?.isSimulatedBySoftware == true, !SharedStore.allowSimulatedLocation {
            fail("가짜 위치가 감지됐어요.")
            return
        }
        let accuracy = loc.horizontalAccuracy
        if accuracy < 0 || accuracy > SpotLock.maxAccuracyMeters {
            fail("위치가 정확하지 않아요 (±\(Int(max(accuracy, 0)))m).\n건물 밖으로 나가서 다시 해 보세요.")
            return
        }
        if -loc.timestamp.timeIntervalSinceNow > SpotLock.maxLocationAgeSeconds {
            fail("위치 정보가 오래됐어요. 다시 해 주세요.")
            return
        }

        // 오차까지 감안해도 모든 장소의 반경 밖이어야 연다 (애매하면 잠김)
        var worst: (place: Place, distance: Double, needed: Double)?
        var nearest = Double.greatestFiniteMagnitude
        for place in places {
            let d = loc.distance(from: CLLocation(latitude: place.latitude, longitude: place.longitude))
            nearest = min(nearest, d)
            let needed = place.radius - (d - accuracy)
            if needed >= 0, needed > (worst?.needed ?? -1) {
                worst = (place, d, needed)
            }
        }

        if let worst {
            let target = exitPoint(from: worst.place, user: loc.coordinate, distance: worst.place.radius + accuracy + 5)
            SharedStore.addLog(LogKind.denied, "\(worst.place.name) 안 · \(Int(worst.distance))m (±\(Int(accuracy))m)")
            denial = Denial(place: worst.place, user: loc.coordinate, accuracy: accuracy,
                            distance: worst.distance, needed: Int(worst.needed.rounded(.up)) + 1, target: target)
            pull()
            return
        }

        do {
            try LockEngine.grantTemporaryUnlock(kind: LogKind.unlocked,
                                                detail: "가장 가까운 장소에서 \(Int(nearest))m (±\(Int(accuracy))m)")
            denial = nil
        } catch {
            fail("다시 잠글 예약을 못 해서 열지 않았어요: \(error.localizedDescription)")
        }
        pull()
    }

    private func fail(_ reason: String) {
        SharedStore.addLog(LogKind.denied, reason)
        pull()
        if denial != nil {
            // 지도 화면이 닫힌 뒤에 알림을 띄운다
            denial = nil
            Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                self.message = reason
            }
        } else {
            message = reason
        }
    }

    /// 장소 중심에서 내 쪽 방향으로 distance만큼 간 지점
    private func exitPoint(from place: Place, user: CLLocationCoordinate2D, distance: Double) -> CLLocationCoordinate2D {
        let metersPerDegLat = 111_320.0
        let metersPerDegLon = 111_320.0 * cos(place.latitude * .pi / 180)
        var dx = (user.longitude - place.longitude) * metersPerDegLon
        var dy = (user.latitude - place.latitude) * metersPerDegLat
        let len = (dx * dx + dy * dy).squareRoot()
        if len < 1 { dx = 0; dy = 1 } else { dx /= len; dy /= len }
        return CLLocationCoordinate2D(latitude: place.latitude + dy * distance / metersPerDegLat,
                                      longitude: place.longitude + dx * distance / metersPerDegLon)
    }

    // MARK: - 긴급 해제 (한 달에 1번, 30초 기다려야 열림)

    func startEmergency() {
        guard isLocked else { return }
        guard SharedStore.emergencyLeftThisMonth > 0 else {
            message = "이번 달 긴급 해제를 이미 썼어요."
            return
        }
        now = Date()
        emergencyStartedAt = now
    }

    func cancelEmergency() {
        emergencyStartedAt = nil
    }

    private func finishEmergency() {
        emergencyStartedAt = nil
        guard isLocked, SharedStore.emergencyLeftThisMonth > 0 else { return }
        do {
            try LockEngine.grantTemporaryUnlock(kind: LogKind.emergency, detail: "이번 달 긴급 해제를 썼어요")
            var dates = SharedStore.emergencyDates
            dates.append(Date())
            SharedStore.emergencyDates = dates
            denial = nil
        } catch {
            message = "다시 잠글 예약을 못 해서 열지 않았어요: \(error.localizedDescription)"
        }
        pull()
    }

    private func describe(_ error: Error) -> String {
        switch error {
        case LocationFailure.servicesOff:
            return "위치 서비스가 꺼져 있어요. 위치를 켜야 열 수 있어요."
        case LocationFailure.denied:
            return "위치 권한이 없어요. 설정에서 SpotLock 위치를 허용해야 열 수 있어요."
        case LocationFailure.failed(let text):
            return "위치를 가져오지 못했어요: \(text)"
        default:
            return error.localizedDescription
        }
    }
}
