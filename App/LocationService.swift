import CoreLocation
import Foundation

enum LocationFailure: Error {
    case servicesOff
    case denied
    case failed(String)
}

/// 버튼을 누른 순간 한 번만 위치를 받아 온다. ("앱 사용 중에만 허용"이면 충분)
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<CLLocation, Error>?
    private var authContinuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var isAuthorized: Bool {
        let s = manager.authorizationStatus
        return s == .authorizedWhenInUse || s == .authorizedAlways
    }

    /// 메인 스레드에서 실행해야 CLLocationManager와 콜백이 같은 스레드에 머문다
    @MainActor
    func fetch() async throws -> CLLocation {
        guard CLLocationManager.locationServicesEnabled() else { throw LocationFailure.servicesOff }

        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                authContinuation = c
                manager.requestWhenInUseAuthorization()
            }
        }
        guard isAuthorized else { throw LocationFailure.denied }

        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<CLLocation, Error>) in
            locationContinuation?.resume(throwing: LocationFailure.failed("새 요청으로 대체됨"))
            locationContinuation = c
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        authContinuation?.resume()
        authContinuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        locationContinuation?.resume(returning: location)
        locationContinuation = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationContinuation?.resume(throwing: LocationFailure.failed(error.localizedDescription))
        locationContinuation = nil
    }
}
