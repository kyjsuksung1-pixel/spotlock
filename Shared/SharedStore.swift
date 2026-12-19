import FamilyControls
import Foundation

struct StudySpot: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    /// 이 반경 안은 "스카 안"으로 본다 (미터)
    var radius: Double
}

struct LockSchedule: Codable, Equatable {
    var enabled = false
    var startHour = 14
    var startMinute = 0
    var endHour = 22
    var endMinute = 0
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

    static var spot: StudySpot? {
        get { load("spot", as: StudySpot.self) }
        set { save("spot", newValue) }
    }

    static var schedule: LockSchedule {
        get { load("schedule", as: LockSchedule.self) ?? LockSchedule() }
        set { save("schedule", newValue) }
    }

    /// 잠금 중에는 앱 삭제도 막는다
    static var strictMode: Bool {
        get { defaults.bool(forKey: "strictMode") }
        set { defaults.set(newValue, forKey: "strictMode") }
    }

    /// 테스트용: Xcode의 가짜 위치를 허용 (디버그 빌드에서만 바꿀 수 있음)
    static var allowSimulatedLocation: Bool {
        get { defaults.bool(forKey: "allowSimulatedLocation") }
        set { defaults.set(newValue, forKey: "allowSimulatedLocation") }
    }

    // MARK: 상태

    /// 지금 잠금 시간인가 (시간표 또는 수동 잠금)
    static var lockActive: Bool {
        get { defaults.bool(forKey: "lockActive") }
        set { defaults.set(newValue, forKey: "lockActive") }
    }

    /// 15분 해제가 끝나는 시각. nil이면 해제 중이 아님
    static var unlockedUntil: Date? {
        get { defaults.object(forKey: "unlockedUntil") as? Date }
        set { defaults.set(newValue, forKey: "unlockedUntil") }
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

    static var unlocksToday: Int {
        log.filter { $0.kind == LogKind.unlocked && Calendar.current.isDateInToday($0.date) }.count
    }
}

enum LogKind {
    static let lockStarted = "잠금 시작"
    static let lockEnded = "잠금 끝"
    static let unlocked = "15분 해제"
    static let denied = "해제 거절"
    static let relocked = "다시 잠김"
    static let emergency = "긴급 해제"
    static let authRevoked = "권한 해제 감지"
}
