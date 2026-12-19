import CoreLocation
import MapKit
import SwiftUI

/// 장소 추가·수정. 지도에서 검색해 고르는 게 기본이고, "지금 위치로"도 된다.
struct PlaceEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let original: Place?

    @State private var name: String
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var radius: Double
    @State private var address = ""
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var camera: MapCameraPosition
    @State private var visibleRegion: MKCoordinateRegion?
    @FocusState private var searchFocused: Bool

    init(original: Place?) {
        self.original = original
        _name = State(initialValue: original?.name ?? "")
        _coordinate = State(initialValue: original?.coordinate)
        _radius = State(initialValue: original?.radius ?? 200)
        if let original {
            _camera = State(initialValue: .region(MKCoordinateRegion(center: original.coordinate,
                                                                    latitudinalMeters: original.radius * 4,
                                                                    longitudinalMeters: original.radius * 4)))
        } else {
            _camera = State(initialValue: .userLocation(fallback: .automatic))
        }
    }

    /// 잠겨 있을 때 고치는 거면 범위를 줄이거나 옮길 수 없다
    private var limited: Bool { original != nil && !model.canEditFreely }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                map
                VStack(spacing: 8) {
                    searchBar
                    if !results.isEmpty { resultList }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
            .overlay(alignment: .bottomTrailing) {
                if !limited {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        Label("지금 위치로", systemImage: "location.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(Color.white, in: Capsule())
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .padding(16)
                    .padding(.bottom, 12)
                }
            }

            panel
        }
        .background(Theme.bg)
        .overlay {
            if model.busy { ProgressView().controlSize(.large) }
        }
    }

    // MARK: - 지도

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let coordinate {
                    MapCircle(center: coordinate, radius: radius)
                        .foregroundStyle(Theme.coral.opacity(0.13))
                        .stroke(Theme.coral, lineWidth: 2)
                    Annotation("", coordinate: coordinate, anchor: .bottom) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.white, Theme.coral)
                    }
                }
                UserAnnotation()
            }
            .onMapCameraChange { context in
                visibleRegion = context.region
            }
            .onTapGesture { point in
                guard !limited, let tapped = proxy.convert(point, from: .local) else { return }
                searchFocused = false
                results = []
                coordinate = tapped
                address = ""
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 48, height: 48)
                    .background(Color.white, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
            }
            .accessibilityLabel("닫기")

            if !limited {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    TextField("장소 검색 (예: 중앙도서관)", text: $query)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                        }
                        .accessibilityLabel("검색어 지우기")
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .background(Color.white, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
            } else {
                Spacer()
            }
        }
    }

    private var resultList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(results.prefix(8).enumerated()), id: \.offset) { index, item in
                    Button {
                        select(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name ?? "이름 없음")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                            Text(item.placemark.title ?? "")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    if index < min(results.count, 8) - 1 { Divider() }
                }
            }
        }
        .frame(maxHeight: 280)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }

    // MARK: - 아래 패널

    private var panel: some View {
        VStack(alignment: .leading, spacing: 16) {
            if coordinate == nil {
                Text("장소를 검색하거나, 지도를 눌러 고르거나, 지금 위치로 등록하세요.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 8)
            } else {
                if !address.isEmpty {
                    Text(address)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("이 장소 이름").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x3A3F4A))
                    TextField("예: 중앙도서관", text: $name)
                        .font(.system(size: 16))
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0xD5D9E0), lineWidth: 1.5))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("잠기는 범위").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x3A3F4A))
                        Spacer()
                        Text("반경 \(Int(radius))m").font(.system(size: 16, weight: .heavy)).monospacedDigit()
                    }
                    Slider(value: $radius, in: (limited ? (original?.radius ?? 100) : 100)...1000, step: 50)
                        .tint(Theme.coral)
                    Text(limited ? "잠겨 있을 때는 범위를 넓히기만 할 수 있어요" : "와이파이 아이패드는 200m 이상 권장")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.muted)
                }
            }

            Button {
                save()
            } label: {
                Text(original == nil ? "등록" : "저장")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(coordinate == nil)
            .opacity(coordinate == nil ? 0.4 : 1)

            if let original, model.canEditFreely {
                Button(role: .destructive) {
                    if model.deletePlace(original) { dismiss() }
                } label: {
                    Text("이 장소 지우기")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
        }
        .padding(20)
        .background(Color.white)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous))
    }

    // MARK: - 동작

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let visibleRegion { request.region = visibleRegion }
        do {
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems
            if results.isEmpty { model.message = "검색 결과가 없어요." }
        } catch {
            results = []
            model.message = "검색 결과가 없어요."
        }
    }

    private func select(_ item: MKMapItem) {
        let c = item.placemark.coordinate
        coordinate = c
        name = item.name ?? name
        address = item.placemark.title ?? ""
        results = []
        searchFocused = false
        withAnimation {
            camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: radius * 4, longitudinalMeters: radius * 4))
        }
    }

    private func useCurrentLocation() async {
        searchFocused = false
        results = []
        guard let loc = await model.currentLocationForRegistration() else { return }
        coordinate = loc.coordinate
        address = "지금 위치 (오차 ±\(Int(loc.horizontalAccuracy))m)"
        if name.isEmpty { name = "지금 위치" }
        withAnimation {
            camera = .region(MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: radius * 4, longitudinalMeters: radius * 4))
        }
    }

    private func save() {
        guard let coordinate else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let place = Place(id: original?.id ?? UUID(),
                          name: trimmed.isEmpty ? "내 장소" : trimmed,
                          latitude: coordinate.latitude,
                          longitude: coordinate.longitude,
                          radius: radius)
        if model.savePlace(place) { dismiss() }
    }
}
