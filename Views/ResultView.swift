import SwiftUI

struct ResultView: View {

    let result: HRVResult

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {

                // ── ヘッダー ──
                headerCard

                // ── 時間領域 ──
                sectionCard(title: "時間領域指標", icon: "clock.fill", color: .blue) {
                    timeDomainRows
                }

                // ── 周波数領域 ──
                sectionCard(title: "周波数領域指標", icon: "waveform.path.ecg", color: .purple) {
                    freqDomainRows
                }

                // ── RR間隔グラフ ──
                sectionCard(title: "RR間隔 トレンド", icon: "chart.line.uptrend.xyaxis", color: .green) {
                    RRTrendView(rrIntervals: result.rrIntervals)
                        .frame(height: 120)
                }

                // ── 解釈ガイド ──
                interpretationCard

                Spacer(minLength: 32)
            }
            .padding(.horizontal)
            .padding(.top, 8)
        }
        .navigationTitle("測定結果")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Cards

    private var headerCard: some View {
        HStack(spacing: 24) {
            bigMetric(value: String(format: "%.0f", result.time.bpm),
                      unit: "BPM", label: "平均心拍数", color: .red)
            Divider().frame(height: 60)
            bigMetric(value: String(format: "%.1f", result.time.rmssd),
                      unit: "ms", label: "rMSSD", color: .blue)
            Divider().frame(height: 60)
            bigMetric(value: String(format: "%.1f", result.time.sdnn),
                      unit: "ms", label: "SDNN", color: .purple)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var timeDomainRows: some View {
        metricRow("AVNN（平均NN間隔）",
                  value: String(format: "%.1f ms", result.time.avnn),
                  note: "平均心拍間隔")
        metricRow("SDNN",
                  value: String(format: "%.1f ms", result.time.sdnn),
                  note: "自律神経全体の活動量")
        metricRow("rMSSD ★",
                  value: String(format: "%.1f ms", result.time.rmssd),
                  note: "副交感神経（迷走神経）の主指標",
                  highlight: true)
        metricRow("NN50",
                  value: "\(result.time.nn50) 拍",
                  note: "隣接差 > 50ms の拍数")
        metricRow("pNN50",
                  value: String(format: "%.1f %%", result.time.pnn50),
                  note: "NN50 の割合")
    }

    @ViewBuilder
    private var freqDomainRows: some View {
        metricRow("TOTPWR",
                  value: String(format: "%.0f ms²", result.frequency.totpwr),
                  note: "自律神経の総活動量 ★")
        metricRow("LF（低周波）",
                  value: String(format: "%.0f ms²", result.frequency.lf),
                  note: "0.04–0.15 Hz")
        metricRow("HF（高周波）",
                  value: String(format: "%.0f ms²", result.frequency.hf),
                  note: "0.15–0.40 Hz（副交感神経）")
        metricRow("LF/HF 比",
                  value: String(format: "%.2f", result.frequency.lfhf),
                  note: lfhfNote)
        metricRow("LF nu",
                  value: String(format: "%.1f %%", result.frequency.lfnu),
                  note: "LF 正規化単位")
        metricRow("HF nu",
                  value: String(format: "%.1f %%", result.frequency.hfnu),
                  note: "HF 正規化単位")
    }

    private var interpretationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("解釈ガイド", systemImage: "info.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            interpretLine(icon: "✅", text: "rMSSD 20–40ms（一般成人）/ 50–100ms以上（アスリート）")
            interpretLine(icon: "✅", text: "SDNN 25–50ms（一般成人）/ 60–150ms以上（アスリート）")
            interpretLine(icon: "⚠️", text: "共鳴呼吸中はLF/HFが20〜60以上になるのが正常反応")
            interpretLine(icon: "📌", text: "測定条件：食後・カフェイン・運動直後は避けると精度が上がります")
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Helpers

    private func sectionCard<Content: View>(title: String,
                                            icon: String,
                                            color: Color,
                                            @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
            content()
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func bigMetric(value: String, unit: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value).font(.title.weight(.bold)).foregroundStyle(color)
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func metricRow(_ name: String, value: String,
                            note: String, highlight: Bool = false) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(highlight ? .primary : .primary)
                    .fontWeight(highlight ? .semibold : .regular)
                Text(note).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(highlight ? .blue : .primary)
        }
        .padding(.vertical, 2)
    }

    private func interpretLine(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(icon).font(.caption)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var lfhfNote: String {
        let v = result.frequency.lfhf
        if v < 1.0  { return "副交感神経優位（リラックス状態）" }
        if v <= 3.0 { return "バランス良好（安静時目安：1〜3）" }
        if v <= 10  { return "やや交感神経優位" }
        return "高値（共鳴呼吸中は正常反応）"
    }
}

// MARK: - RR Trend Chart

struct RRTrendView: View {

    let rrIntervals: [Double]

    var body: some View {
        GeometryReader { geo in
            let minRR = (rrIntervals.min() ?? 600) - 20
            let maxRR = (rrIntervals.max() ?? 1000) + 20
            let range = maxRR - minRR

            ZStack(alignment: .bottomLeading) {
                // グリッド線（3本）
                ForEach(0..<3) { i in
                    let y = geo.size.height * Double(i) / 2.0
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(Color(.systemGray5), lineWidth: 0.5)
                }

                // RRトレンドライン
                if rrIntervals.count > 1 {
                    Path { path in
                        let step = geo.size.width / Double(rrIntervals.count - 1)
                        for (i, rr) in rrIntervals.enumerated() {
                            let x = Double(i) * step
                            let y = geo.size.height * (1 - (rr - minRR) / range)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else       { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                    // ドット
                    ForEach(Array(rrIntervals.enumerated()), id: \.offset) { i, rr in
                        let step = geo.size.width / Double(rrIntervals.count - 1)
                        let x = Double(i) * step
                        let y = geo.size.height * (1 - (rr - minRR) / range)
                        Circle()
                            .fill(Color.green)
                            .frame(width: 4, height: 4)
                            .position(x: x, y: y)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}
