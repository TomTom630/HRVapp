import Accelerate
import Foundation

class PPGProcessor {

    let fps: Double = 30.0

    // MARK: - Detrend（平均除去）

    func detrend(_ signal: [Double]) -> [Double] {
        let mean = signal.reduce(0, +) / Double(signal.count)
        return signal.map { $0 - mean }
    }

    // MARK: - Bandpass filter (0.5–4.0 Hz, 2nd-order Butterworth)
    // 係数は scipy.signal.butter(2, [0.5, 4.0], btype='band', fs=30, output='sos') で算出

    func bandpassFilter(_ signal: [Double]) -> [Double] {
        guard signal.count > 10 else { return signal }

        // SOS (second-order sections): [b0, b1, b2, 1, a1, a2] × 2 sections
        // Section 1: highpass at 0.5 Hz
        let b1: [Double] = [ 0.93552671, -1.87105341,  0.93552671]
        let a1: [Double] = [ 1.0,        -1.86689228,  0.87521640]
        // Section 2: lowpass at 4.0 Hz
        let b2: [Double] = [ 0.09763107,  0.19526215,  0.09763107]
        let a2: [Double] = [ 1.0,        -0.94280904,  0.33333333]

        let s1 = iirFilter(signal, b: b1, a: a1)
        let s2 = iirFilter(s1,     b: b2, a: a2)
        return s2
    }

    private func iirFilter(_ x: [Double], b: [Double], a: [Double]) -> [Double] {
        var y = [Double](repeating: 0, count: x.count)
        for n in 0..<x.count {
            var val = b[0] * x[n]
            if n >= 1 { val += b[1] * x[n-1] - a[1] * y[n-1] }
            if n >= 2 { val += b[2] * x[n-2] - a[2] * y[n-2] }
            y[n] = val
        }
        return y
    }

    // MARK: - Peak detection

    /// 生理的範囲内のピーク（心拍）インデックスを返す
    func detectPeaks(in signal: [Double]) -> [Int] {
        // 最小ピーク間距離 = 0.4秒（150BPM上限）
        let minDist = Int(fps * 0.4)
        var peaks: [Int] = []

        for i in 1..<(signal.count - 1) {
            guard signal[i] > signal[i-1], signal[i] > signal[i+1] else { continue }

            if let last = peaks.last {
                if i - last < minDist {
                    // 直前のピークより高ければ置き換え
                    if signal[i] > signal[last] { peaks[peaks.count - 1] = i }
                } else {
                    peaks.append(i)
                }
            } else {
                peaks.append(i)
            }
        }
        return peaks
    }

    // MARK: - RR intervals

    /// ピーク列とタイムスタンプからRR間隔（ms）を算出し、異常値を除外して返す
    func computeRRIntervals(peaks: [Int], timestamps: [Double]) -> [Double] {
        guard peaks.count >= 2 else { return [] }

        var rr: [Double] = []
        for i in 1..<peaks.count {
            let interval = (timestamps[peaks[i]] - timestamps[peaks[i-1]]) * 1000.0
            // 生理的範囲: 300–2000ms (30–200 BPM)
            if interval >= 300 && interval <= 2000 { rr.append(interval) }
        }

        // 外れ値除去: 中央値 ±30% を超えるRRを除外
        guard !rr.isEmpty else { return [] }
        let sorted = rr.sorted()
        let median = sorted[sorted.count / 2]
        return rr.filter { abs($0 - median) / median < 0.30 }
    }
}
