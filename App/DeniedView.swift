import CoreLocation
import MapKit
import SwiftUI

/// 아직 장소 안일 때: 글 대신 지도로 보여 준다
struct DeniedView: View {
    @EnvironmentObject var model: AppModel
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ZStack(alignment: .bottom) {
            if let denial = model.denial {
                mapView(denial)
                    .ignoresSafeArea()
                    .onAppear { camera = .region(region(for: denial)) }
                    .onChange(of: denial.id) { _, _ in
                        withAnimation { camera = .region(region(for: denial)) }
                    }
                topBar(denial)
                panel(denial)
            }
        }
        .overlay {
            if model.busy {
                VStack(spacing: 10) {
                    ProgressView().controlSize(.large)
                    Text("위치 확인 중").font(.system(size: 14, weight: .semibold))
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    private func mapView(_ denial: Denial) -> some View {
        Map(position: $camera) {
            ForEach(model.places) { place in
                MapCircle(center: place.coordinate, radius: place.radius)
                    .foregroundStyle(Theme.coral.opacity(0.14))
                    .stroke(Theme.coral, lineWidth: 3)
            }
            ForEach(model.places) { place in
                Annotation("", coordinate: place.coordinate, anchor: .bottom) {
                    VStack(spacing: 2) {
                        Label(place.name, systemImage: "lock.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Theme.coral, in: Capsule())
                        Image(systemName: "mappin")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Theme.coral)
                    }
                }
            }
            MapPolyline(coordinates: [denial.user, denial.target])
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 9]))
            Annotation("", coordinate: denial.target) {
                VStack(spacing: 6) {
                    Label("\(denial.needed)m", systemImage: "lock.open.fill")
                        .font(.system(size: 17, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(Theme.ink, in: Capsule())
                    Circle()
                        .fill(Theme.green)
                        .frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.white, lineWidth: 3))
                }
                .offset(y: -22)
            }
            Annotation("", coordinate: denial.user) {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(Theme.blue.opacity(0.18)).frame(width: 52, height: 52)
                        Circle().fill(Theme.blue).frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                    }
                    Text("나")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Theme.blue, in: Capsule())
                }
                .offset(y: 15)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }

    private func topBar(_ denial: Denial) -> some View {
        VStack {
            HStack {
                Button {
                    model.denial = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 46, height: 46)
                        .background(Color.white, in: Circle())
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                }
                .accessibilityLabel("닫기")
                Spacer()
                Text("위치 오차 ±\(Int(denial.accuracy))m")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Color.white, in: Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            Spacer()
        }
    }

    private func panel(_ denial: Denial) -> some View {
        VStack(spacing: 14) {
            Capsule().fill(Color(hex: 0xD5D9E0)).frame(width: 40, height: 5)
            HStack(spacing: 10) {
                Circle().fill(Theme.blue).frame(width: 14, height: 14)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.coralSoft)
                        Capsule().fill(Theme.coral).frame(width: geo.size.width * denial.progress)
                    }
                }
                .frame(height: 10)
                Circle().fill(Theme.green).frame(width: 14, height: 14)
            }
            .accessibilityElement()
            .accessibilityLabel("\(denial.needed)m 더 가면 열려요")

            Button("다시 확인하기") {
                Task { await model.tryUnlock() }
            }
            .buttonStyle(PrimaryButtonStyle())

            if model.emergencyLeft > 0 {
                Button {
                    model.denial = nil
                    Task {
                        // 지도 화면이 닫힌 뒤에 긴급 해제 창을 띄운다
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        model.startEmergency()
                    }
                } label: {
                    Text("긴급 해제 · 이번 달 \(model.emergencyLeft)번 · \(SpotLock.emergencyWaitSeconds)초 대기")
                        .font(.system(size: 13))
                        .foregroundStyle(Color(hex: 0xB3341A))
                        .frame(minHeight: 36)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 30)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.08), radius: 10, y: -4)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    // MARK: - 계산

    /// 장소 원과 목표 지점이 다 보이고, 아래 패널에 가리지 않게 조금 위로 올린 영역
    private func region(for denial: Denial) -> MKCoordinateRegion {
        let center = CLLocationCoordinate2D(latitude: (denial.place.latitude + denial.target.latitude) / 2,
                                            longitude: (denial.place.longitude + denial.target.longitude) / 2)
        let gap = CLLocation(latitude: denial.place.latitude, longitude: denial.place.longitude)
            .distance(from: CLLocation(latitude: denial.target.latitude, longitude: denial.target.longitude))
        let meters = max(denial.place.radius * 2.8, gap * 2.6, 400)
        let shifted = CLLocationCoordinate2D(latitude: center.latitude - meters * 0.18 / 111_320, longitude: center.longitude)
        return MKCoordinateRegion(center: shifted, latitudinalMeters: meters, longitudinalMeters: meters)
    }
}
