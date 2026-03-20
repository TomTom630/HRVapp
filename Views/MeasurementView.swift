import SwiftUI
import Combine

struct MeasurementView: View {

    @StateObject private var camera    = PPGCameraManager()
    @StateObject private var viewModel = MeasurementViewModel()
    @State private var navigateToResult = false

    let measureDuration: Double = 60.0  // 測定時間（秒）

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemBackground).ignoresSafeArea()

                VStack(spacing: 24) {

                    // ── ヘッダー ──
                    Text("HRV 測定")
                        .font(.title2.weight(.semibold))
                        .padding(.top, 16)

                    // ── 指示 ──
                    instructionCard

                    // ── PPG 波形グラフ ──
                    PPGWaveformView(signal: viewModel.displaySignal,
                                   isActive: viewModel.isRunning)
                        .frame(height: 140)
                        .padding(.horizontal)

                    // ── 進捗 ──
                    progressSection

                    // ── 開始 / 停止ボタン ──
                    controlButton

                    Spacer()
                }
            }
            .navigationDestination(isPresented: $navigateToResult) {
                if let result = viewModel.result {
                    ResultView(result: result)
                }
            }
            .onAppear {
                viewModel.setup(camera: camera,
                                duration: measureDuration,
                                onComplete: { navigateToResult = true })
            }
            .onDisappear { camera.stop() }
            .alert("エラー", isPresented: .constant(camera.errorMessage != nil)) {
                Button("OK") {}
            } message: {
                Text(camera.errorMessage ?? "")
            }
        }
    }

    // MARK: Sub views

    private var instructionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.point.up.fill")
                .font(.title2)
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text("指先をカメラに当ててください")
                    .font(.subheadline.weight(.medium))
                Text("レンズとフラッシュを指で覆い、静止してください")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private var progressSection: some View {
        VStack(spacing: 8) {
            // プログレスバー
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.systemGray5))
                    Capsule()
                        .fill(progressColor)
                        .frame(width: geo.size.width * viewModel.progress)
                        .animation(.linear(duration: 0.5), value: viewModel.progress)
                }
            }
            .frame(height: 8)
            .padding(.horizontal)

            // 残り時間 / 心拍数
            HStack {
                Label("\(viewModel.remainingSeconds)秒", systemImage: "timer")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.currentBPM > 0 {
                    Label(String(format: "%.0f BPM", viewModel.currentBPM),
                          systemImage: "heart.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
            .padding(.horizontal)
        }
    }

    private var controlButton: some View {
        Button(action: viewModel.toggleMeasurement) {
            Label(viewModel.isRunning ? "計測停止" : "計測開始",
                  systemImage: viewModel.isRunning ? "stop.circle.fill" : "play.circle.fill")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(viewModel.isRunning ? Color.red : Color.accentColor,
                            in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
        }
        .padding(.horizontal)
    }

    private var progressColor: Color {
        viewModel.progress < 0.5 ? .accentColor :
        viewModel.progress < 0.8 ? .orange : .green
    }
}

// MARK: - ViewModel

@MainActor
class MeasurementViewModel: ObservableObject {

    @Published var displaySignal: [Double] = []
    @Published var isRunning = false
    @Published var progress: Double = 0
    @Published var remainingSeconds: Int = 60
    @Published var currentBPM: Double = 0
    @Published var result: HRVResult?

    private var camera: PPGCameraManager?
    private var duration: Double = 60
    private var startTime: Date?
    private var timer: AnyCancellable?
    private var cameraObserver: AnyCancellable?
    private var onComplete: (() -> Void)?

    private let processor  = PPGProcessor()
    private let calculator = HRVCalculator()

    func setup(camera: PPGCameraManager, duration: Double, onComplete: @escaping () -> Void) {
        self.camera     = camera
        self.duration   = duration
        self.onComplete = onComplete
        remainingSeconds = Int(duration)

        // カメラのPPG値を監視してリアルタイムグラフ更新
        cameraObserver = camera.$ppgValue
            .receive(on: DispatchQueue.main)
            .sink { [weak self] val in
                guard let self, self.isRunning else { return }
                self.displaySignal.append(val)
                // 表示用は直近150サンプル（5秒分）
                if self.displaySignal.count > 150 {
                    self.displaySignal.removeFirst()
                }
            }
    }

    func toggleMeasurement() {
        if isRunning {
            stopMeasurement()
        } else {
            startMeasurement()
        }
    }

    private func startMeasurement() {
        guard let camera else { return }
        camera.reset()
        displaySignal.removeAll()
        progress = 0
        currentBPM = 0
        startTime = Date()
        isRunning = true

        camera.requestPermissionAndStart()

        // 1秒ごとに進捗・暫定BPMを更新
        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                let elapsed = Date().timeIntervalSince(self.startTime ?? Date())
                self.progress = min(elapsed / self.duration, 1.0)
                self.remainingSeconds = max(0, Int(self.duration - elapsed))

                // 暫定BPM表示（10秒以上溜まったら）
                if camera.ppgSignal.count > 300 {
                    self.updateCurrentBPM(signal: camera.ppgSignal,
                                         timestamps: camera.timestamps)
                }

                if elapsed >= self.duration { self.finishMeasurement() }
            }
    }

    private func stopMeasurement() {
        timer?.cancel()
        camera?.stop()
        isRunning = false
    }

    private func finishMeasurement() {
        stopMeasurement()
        guard let camera else { return }

        // 最終HRV計算
        let signal = camera.ppgSignal
        let times  = camera.timestamps
        guard signal.count > 60 else { return }

        let detrended = processor.detrend(signal)
        let filtered  = processor.bandpassFilter(detrended)
        let peaks     = processor.detectPeaks(in: filtered)
        let rr        = processor.computeRRIntervals(peaks: peaks, timestamps: times)

        if let hrvResult = calculator.calculate(rrIntervals: rr, timestamps: times) {
            self.result = hrvResult
            self.onComplete?()
        }
    }

    private func updateCurrentBPM(signal: [Double], timestamps: [Double]) {
        let tail = Array(signal.suffix(300))
        let det  = processor.detrend(tail)
        let flt  = processor.bandpassFilter(det)
        let peaks = processor.detectPeaks(in: flt)
        let rr   = processor.computeRRIntervals(peaks: peaks,
                                                 timestamps: Array(timestamps.suffix(300)))
        guard !rr.isEmpty else { return }
        let avnn = rr.reduce(0, +) / Double(rr.count)
        currentBPM = 60_000.0 / avnn
    }
}

// MARK: - PPG Waveform View

struct PPGWaveformView: View {

    let signal: [Double]
    let isActive: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemBackground))

                if signal.count > 2 {
                    waveformPath(in: geo.size)
                        .stroke(isActive ? Color.red : Color.gray,
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .animation(.easeInOut(duration: 0.1), value: signal.count)
                } else {
                    Text("波形取得中...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func waveformPath(in size: CGSize) -> Path {
        let minVal = signal.min() ?? 0
        let maxVal = signal.max() ?? 1
        let range  = maxVal - minVal

        return Path { path in
            let step = size.width / Double(signal.count - 1)
            for (i, val) in signal.enumerated() {
                let x = Double(i) * step
                let normalized = range > 0 ? (val - minVal) / range : 0.5
                let y = size.height * (1 - normalized * 0.8 - 0.1)
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else       { path.addLine(to: CGPoint(x: x, y: y)) }
            }
        }
    }
}
