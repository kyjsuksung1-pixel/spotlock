import FamilyControls
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var showPicker = false
    @State private var pickerSelection = FamilyActivitySelection()
    @State private var radius: Double = 200
    @State private var draftSchedule = LockSchedule()
    @State private var manualHours = 2

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Form {
                statusSection
                if !model.authorized {
                    permissionSection
                }
                appsSection
                spotSection
                scheduleSection
                optionsSection
                logSection
            }
            .navigationTitle("SpotLock")
            .disabled(model.busy)
            .overlay {
                if model.busy {
                    ProgressView().controlSize(.large)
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
        }
        .onAppear {
            model.refresh()
            radius = model.spot?.radius ?? 200
            draftSchedule = model.schedule
        }
        .onReceive(ticker) { model.tick($0) }
    }

    // MARK: - 상태

    private var statusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label(statusTitle, systemImage: statusIcon)
                    .font(.title2.bold())
                    .foregroundStyle(statusColor)
                Text(statusDetail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)

            if model.lockActive && !model.isUnlockedNow {
                Button {
                    Task { await model.tryUnlock() }
                } label: {
                    Label("위치 확인하고 \(SpotLock.unlockMinutes)분 열기", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            if !model.lockActive {
                Stepper("지금부터 \(manualHours)시간 잠금", value: $manualHours, in: 1...12)
                Button {
                    model.startManualLock(hours: manualHours)
                } label: {
                    Label("지금 잠금 시작", systemImage: "lock.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
        }
    }

    private var statusTitle: String {
        if !model.lockActive { return "잠금 꺼짐" }
        return model.isUnlockedNow ? "잠깐 열림" : "잠금 중"
    }

    private var statusIcon: String {
        if !model.lockActive { return "lock.open" }
        return model.isUnlockedNow ? "timer" : "lock.fill"
    }

    private var statusColor: Color {
        if !model.lockActive { return .secondary }
        return model.isUnlockedNow ? .orange : .red
    }

    private var statusDetail: String {
        if !model.lockActive { return "잠금 시간이 아니에요. 아래에서 지금 바로 잠그거나 시간표를 설정하세요." }
        if model.isUnlockedNow, let until = model.unlockedUntil {
            let left = max(0, Int(until.timeIntervalSince(model.now)))
            return String(format: "%d:%02d 뒤에 다시 잠겨요", left / 60, left % 60)
        }
        return "스카 밖이라는 게 확인돼야 \(SpotLock.unlockMinutes)분 열려요. 위치를 끄면 열리지 않아요. 오늘 해제 \(SharedStore.unlocksToday)번"
    }

    // MARK: - 권한

    private var permissionSection: some View {
        Section("처음 설정") {
            Text("스크린타임 권한(앱 잠금)과 알림 권한이 필요해요. 위치는 '앱 사용 중에만 허용'이면 충분해요.")
                .font(.footnote)
            Button("권한 허용하기") {
                Task { await model.requestPermissions() }
            }
        }
    }

    // MARK: - 설정

    private var appsSection: some View {
        Section {
            HStack {
                Text("잠글 앱")
                Spacer()
                Text(model.selectionSummary).foregroundStyle(.secondary)
            }
            Button("앱 고르기") {
                pickerSelection = model.selection
                showPicker = true
            }
            .disabled(model.lockActive || !model.authorized)
        } header: {
            Text("1. 잠글 앱")
        } footer: {
            if model.lockActive { Text("잠금 중에는 바꿀 수 없어요.") }
        }
    }

    private var spotSection: some View {
        Section {
            if let spot = model.spot {
                LabeledContent("등록된 위치", value: String(format: "%.5f, %.5f", spot.latitude, spot.longitude))
            } else {
                Text("아직 등록 안 됨").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading) {
                Text("반경 \(Int(radius))m 안은 '스카 안'으로 봐요")
                Slider(value: $radius, in: 100...1000, step: 50, onEditingChanged: { editing in
                    if !editing { model.setRadius(radius) }
                })
            }
            Button("지금 있는 곳을 스카로 등록") {
                Task { await model.registerSpotHere(radius: radius) }
            }
        } header: {
            Text("2. 스카 위치")
        } footer: {
            Text("스카에 앉은 상태에서 등록하세요. 와이파이 전용 아이패드는 오차가 커서 반경을 넉넉히(200m 이상) 잡는 게 좋아요.")
        }
        .disabled(model.lockActive)
    }

    private var scheduleSection: some View {
        Section {
            Toggle("매일 이 시간엔 잠금", isOn: $draftSchedule.enabled)
            DatePicker("시작", selection: timeBinding(hour: \.startHour, minute: \.startMinute), displayedComponents: .hourAndMinute)
            DatePicker("끝", selection: timeBinding(hour: \.endHour, minute: \.endMinute), displayedComponents: .hourAndMinute)
            Button("시간표 저장") { model.saveSchedule(draftSchedule) }
        } header: {
            Text("3. 시간표 (선택)")
        } footer: {
            Text("시간표 시간에는 앱이 꺼져 있어도 자동으로 잠겨요.")
        }
        .disabled(model.lockActive)
    }

    private var optionsSection: some View {
        Section {
            Toggle("엄격 모드: 잠금 중 앱 삭제 막기", isOn: Binding(get: { model.strictMode }, set: { model.setStrictMode($0) }))
                .disabled(model.lockActive)
            #if DEBUG
            Toggle("테스트: Xcode 가짜 위치 허용", isOn: Binding(get: { model.allowSimulated }, set: { model.setAllowSimulated($0) }))
            #endif
            Button(role: .destructive) {
                model.emergencyUnlock()
            } label: {
                Text("긴급 해제 (이번 달 \(model.emergencyLeft)번 남음)")
            }
            .disabled(!model.lockActive || model.emergencyLeft == 0)
        } header: {
            Text("옵션")
        } footer: {
            Text("엄격 모드는 잠금 중 이 기기의 모든 앱 삭제를 막아요. 긴급 해제는 오늘 잠금을 끝내고 기록에 남아요.\n\(buildLabel)")
        }
    }

    private var logSection: some View {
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
    }

    /// OTA로 새 빌드가 깔렸는지 확인용
    private var buildLabel: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "버전 \(version) (빌드 \(build))"
    }

    private func timeBinding(hour: WritableKeyPath<LockSchedule, Int>, minute: WritableKeyPath<LockSchedule, Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: draftSchedule[keyPath: hour],
                                      minute: draftSchedule[keyPath: minute],
                                      second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                draftSchedule[keyPath: hour] = c.hour ?? 0
                draftSchedule[keyPath: minute] = c.minute ?? 0
            }
        )
    }
}
