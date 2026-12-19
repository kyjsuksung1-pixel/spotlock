import FamilyControls
import Foundation

/// 사용자가 이름을 붙여 등록한 장소. 이 반경 안에 있으면 앱이 열리지 않는다.
struct Place: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    /// 미터
    var radius: Double
}

/// 예전 버전의 "스카" 한 곳 (옮겨 담는 데만 쓴다)
private struct LegacySpot: Codable {
    var latitude: Double
    var longitude: Double
    var radius: Double
}

struct LogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var kind: String
    var detail: String
}

/// App Group 공용 저장소. 앱과 세 확장 프로그램이 같은 값을 읽고 쓴다.
enum SharedStore {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: SpotLock.appGroupID) ?? .standard
    }

    private static func load<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ key: String, _ value: T?) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: 설정

    static var selection: FamilyActivitySelection {
        get { load("selection", as: FamilyActivitySelection.self) ?? FamilyActivitySelection() }
        set { save("selection", newValue) }
    }

    static var places: [Place] {
        get { load("places", as: [Place].self) ?? [] }
        set { save("places", newValue) }
    }

    /// 잠겨 있는 동안 기기의 앱 삭제도 막는다
    static var strictMode: Bool {
        get { defaults.object(forKey: "strictMode") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "strictMode") }
    }

    /// 테스트용: Xcode의 가짜 위치를 허용 (디버그 빌드에서만 바꿀 수 있음)
    static var allowSimulatedLocation: Bool {
        get { defaults.bool(forKey: "allowSimulatedLocation") }
        set { defaults.set(newValue, forKey: "allowSimulatedLocation") }
    }

    // MARK: 상태

    /// 잠금이 켜져 있는가. 켜져 있으면 기본은 잠김이고, 장소 밖임을 인증할 때만 잠깐 열린다.
    static var armed: Bool {
        get { defaults.bool(forKey: "armed") }
        set { defaults.set(newValue, forKey: "armed") }
    }

    /// 해제가 끝나는 시각. nil이면 해제 중이 아님
    static var unlockedUntil: Date? {
        get { defaults.object(forKey: "unlockedUntil") as? Date }
        set { defaults.set(newValue, forKey: "unlockedUntil") }
    }

    /// 잠긴 앱 화면에서 "이 장소가 아님 인증하기"를 누른 시각
    static var verifyRequestedAt: Date? {
        get { defaults.object(forKey: "verifyRequestedAt") as? Date }
        set { defaults.set(newValue, forKey: "verifyRequestedAt") }
    }

    /// 스크린타임 권한을 받은 적이 있는가 (권한을 꺼버린 것을 감지하는 데 쓴다)
    static var wasAuthorized: Bool {
        get { defaults.bool(forKey: "wasAuthorized") }
        set { defaults.set(newValue, forKey: "wasAuthorized") }
    }

    static var emergencyDates: [Date] {
        get { load("emergencyDates", as: [Date].self) ?? [] }
        set { save("emergencyDates", newValue) }
    }

    static var emergencyLeftThisMonth: Int {
        let cal = Calendar.current
        let used = emergencyDates.filter { cal.isDate($0, equalTo: Date(), toGranularity: .month) }.count
        return max(0, SpotLock.emergencyPerMonth - used)
    }

    // MARK: 예전 버전에서 옮기기

    static func migrateIfNeeded() {
        guard !defaults.bool(forKey: "migratedV2") else { return }
        if places.isEmpty, let old = load("spot", as: LegacySpot.self) {
            places = [Place(name: "스카", latitude: old.latitude, longitude: old.longitude, radius: old.radius)]
        }
        if defaults.bool(forKey: "lockActive") {
            armed = true
        }
        defaults.removeObject(forKey: "spot")
        defaults.removeObject(forKey: "schedule")
        defaults.removeObject(forKey: "lockActive")
        defaults.set(true, forKey: "migratedV2")
    }

    // MARK: 기록

    static var log: [LogEntry] {
        get { load("log", as: [LogEntry].self) ?? [] }
        set { save("log", newValue) }
    }

    static func addLog(_ kind: String, _ detail: String = "") {
        var entries = log
        entries.insert(LogEntry(date: Date(), kind: kind, detail: detail), at: 0)
        if entries.count > 300 { entries = Array(entries.prefix(300)) }
        log = entries
    }
}

enum LogKind {
    static let lockStarted = "잠금 시작"
    static let lockEnded = "잠금 끔"
    static let unlocked = "1시간 열림"
    static let denied = "인증 실패"
    static let relocked = "다시 잠김"
    static let emergency = "긴급 해제"
    static let authRevoked = "권한 해제 감지"
}
