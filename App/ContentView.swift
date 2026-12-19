import FamilyControls
import SwiftUI

enum PlaceSheet: Identifiable {
    case new
    case edit(Place)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let p): return p.id.uuidString
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var pickerSelection = FamilyActivitySelection()
    @State private var placeSheet: PlaceSheet?
    @State private var showSettings = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if !model.authorized {
                    permissionCard
                }
                if model.armed {
                    lockCard
                } else {
                    setupCard
                }
                placesCard
                if model.isLocked {
                    Button {
                        model.startEmergency()
                    } label: {
                        Text(model.emergencyLeft > 0 ? "긴급 해제 · 이번 달 \(model.emergencyLeft)번 · \(SpotLock.emergencyWaitSeconds)초 대기" : "이번 달 긴급 해제를 썼어요")
                            .font(.system(size: 13))
                            .foregroundStyle(model.emergencyLeft > 0 ? Color(hex: 0xB3341A) : Theme.muted)
                            .frame(minHeight: 44)
                    }
                    .disabled(model.emergencyLeft == 0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .overlay {
            if model.busy {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.large)
                        Text("위치 확인 중").font(.system(size: 14, weight: .semibold))
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
        .alert("알림", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("확인", role: .cancel) { model.message = nil }
        } message: {
            Text(model.message ?? "")
        }
        .familyActivityPicker(isPresented: $showPicker, selection: $pickerSelection)
        .onChange(of: showPicker) { _, isShown in
            if !isShown { model.saveSelection(pickerSelection) }
        }
        .sheet(item: $placeSheet) { sheet in
            switch sheet {
            case .new: PlaceEditor(original: nil).environmentObject(model)
            case .edit(let place): PlaceEditor(original: place).environmentObject(model)
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView().environmentObject(model) }
        .sheet(isPresented: Binding(get: { model.emergencyStartedAt != nil }, set: { if !$0 { model.cancelEmergency() } })) {
            EmergencyView()
                .environmentObject(model)
                .presentationDetents([.height(340)])
                .interactiveDismissDisabled()
        }
        .fullScreenCover(isPresented: Binding(get: { model.denial != nil }, set: { if !$0 { model.denial = nil } })) {
            DeniedView()
                .environmentObject(model)
        }
        .onAppear { model.refresh() }
        .onReceive(ticker) { model.tick($0) }
    }

    // MARK: - 머리

    private var header: some View {
        HStack {
            Text("SpotLock")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .background(Color.white, in: Circle())
            }
            .accessibilityLabel("설정")
        }
        .padding(.top, 8)
    }

    // MARK: - 권한

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("스크린타임 권한이 필요해요")
                .font(.system(size: 17, weight: .bold))
            Text("앱을 잠그려면 스크린타임 권한이 있어야 해요. 기기 암호가 켜져 있어야 허용할 수 있어요.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
            Button("권한 허용하기") {
                Task { await model.requestPermissions() }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .card()
    }

    // MARK: - 잠금 카드

    private var appsHeader: some View {
        HStack {
            Text(model.hasSelection ? "잠근 앱 \(model.selection.lockedItems.count)개" : "잠글 앱")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Button(model.hasSelection ? (model.canEditFreely ? "바꾸기" : "추가") : "고르기") {
                pickerSelection = model.selection
                showPicker = true
            }
            .buttonStyle(PillButtonStyle())
            .disabled(!model.authorized)
        }
    }

    private var lockCard: some View {
        let items = model.selection.lockedItems
        let grid = AppGrid(items: items)
        return VStack(alignment: .leading, spacing: 18) {
            appsHeader
            grid
                .padding(.vertical, 10)
                .overlay {
                    if model.isLocked { RibbonOverlay(rows: grid.rows) }
                }
            if model.isUnlockedNow {
                RewindRibbon(progress: model.unlockProgress, remaining: model.remainingText)
                Button {
                    model.relockNow()
                } label: {
                    Label("지금 다시 잠그기", systemImage: "lock.fill")
                }
                .buttonStyle(OutlineButtonStyle())
            } else {
                Button {
                    Task { await model.tryUnlock() }
                } label: {
                    Label("이 장소가 아님 인증하기", systemImage: "mappin.and.ellipse")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .card()
    }

    // MARK: - 처음 설정

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("시작하기")
                .font(.system(size: 17, weight: .bold))
            stepRow(1, "장소 등록", done: !model.places.isEmpty) { placeSheet = .new }
            stepRow(2, "잠글 앱 고르기", done: model.hasSelection) {
                pickerSelection = model.selection
                showPicker = true
            }
            if model.hasSelection {
                AppGrid(items: model.selection.lockedItems)
            }
            Button {
                model.startLock()
            } label: {
                Label("잠금 시작", systemImage: "lock.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!(model.authorized && model.hasSelection && !model.places.isEmpty))
            .opacity(model.authorized && model.hasSelection && !model.places.isEmpty ? 1 : 0.4)
            Text("시작하면 앱이 늘 잠겨 있고, 등록한 장소 밖이라는 걸 인증할 때만 1시간 열려요.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
        }
        .card()
    }

    private func stepRow(_ n: Int, _ title: String, done: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(done ? Theme.green : Theme.bg).frame(width: 30, height: 30)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                } else {
                    Text("\(n)").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.muted)
                }
            }
            Text(title).font(.system(size: 15, weight: .medium))
            Spacer()
            Button(done ? "바꾸기" : "하기", action: action)
                .buttonStyle(PillButtonStyle())
                .disabled(!model.authorized && n == 2)
        }
    }

    // MARK: - 내 장소

    private var placesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("내 장소").font(.system(size: 15, weight: .bold))
                Spacer()
                Button("추가") { placeSheet = .new }
                    .buttonStyle(PillButtonStyle())
            }
            .padding(.bottom, 4)

            if model.places.isEmpty {
                Text("아직 없어요. 지도에서 찾아 등록하세요.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 12)
            }
            ForEach(Array(model.places.enumerated()), id: \.element.id) { index, place in
                HStack(spacing: 12) {
                    Image(systemName: "mappin")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.coral)
                        .frame(width: 36, height: 36)
                        .background(Theme.coralSoft, in: Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(place.name).font(.system(size: 15, weight: .medium))
                        Text("반경 \(Int(place.radius))m").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    if model.canEditFreely {
                        Button("수정") { placeSheet = .edit(place) }
                            .buttonStyle(PillButtonStyle())
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(hex: 0x8A909C))
                            .accessibilityLabel("잠겨 있어 지울 수 없음")
                    }
                }
                .padding(.vertical, 10)
                if index < model.places.count - 1 {
                    Divider().overlay(Theme.line)
                }
            }

            if model.armed {
                Divider().overlay(Theme.line).padding(.top, 2)
                Text(model.isLocked ? "잠겨 있을 때는 장소를 지우거나 줄일 수 없어요" : "열려 있는 동안만 장소를 지우거나 줄일 수 있어요")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
            }
        }
        .card()
    }
}

// MARK: - 긴급 해제 기다리기

struct EmergencyView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.coralSoft, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: Double(model.emergencySecondsLeft) / Double(SpotLock.emergencyWaitSeconds))
                    .stroke(Theme.coral, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: model.emergencySecondsLeft)
                Text("\(model.emergencySecondsLeft)")
                    .font(.system(size: 40, weight: .heavy))
                    .monospacedDigit()
            }
            .frame(width: 130, height: 130)
            .padding(.top, 24)
            Text("이번 달 긴급 해제를 써요. \(SpotLock.unlockMinutes / 60)시간 열려요.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
            Button("그만두기") { model.cancelEmergency() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 설정

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("엄격 모드", isOn: Binding(get: { model.strictMode }, set: { model.setStrictMode($0) }))
                        .disabled(!model.canEditFreely)
                } footer: {
                    Text("잠겨 있는 동안 이 기기의 앱 삭제를 막아요. 열려 있을 때만 바꿀 수 있어요.")
                }

                Section {
                    LabeledContent("긴급 해제", value: "이번 달 \(model.emergencyLeft)번 남음")
                    LabeledContent("인증하면 열리는 시간", value: "\(SpotLock.unlockMinutes / 60)시간")
                    #if DEBUG
                    Toggle("테스트: Xcode 가짜 위치 허용", isOn: Binding(get: { model.allowSimulated }, set: { model.setAllowSimulated($0) }))
                    #endif
                }

                Section("기록") {
                    if model.log.isEmpty {
                        Text("아직 없어요").foregroundStyle(.secondary)
                    }
                    ForEach(model.log.prefix(50)) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(entry.kind).bold()
                                Spacer()
                                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if !entry.detail.isEmpty {
                                Text(entry.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Text(buildLabel).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    /// OTA로 새 빌드가 깔렸는지 확인용
    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "버전 \(version) (빌드 \(build))"
    }
}
