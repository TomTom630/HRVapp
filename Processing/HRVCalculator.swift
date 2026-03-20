import Accelerate
import Foundation

// MARK: - Result models

struct TimeDomainHRV {
    let avnn:   Double  // 平均NN間隔 (ms)
    let sdnn:   Double  // 標準偏差 (ms)
    let rmssd:  Double  // 隣接差の二乗平均平方根 (ms) ★副交感神経指標
    let nn50:   Int     // 隣接差 > 50ms の拍数
    let pnn50:  Double  // NN50の割合 (%)
    let bpm:    Double  // 平均心拍数
}

struct FrequencyDomainHRV {
    let totpwr: Double  // 全帯域パワー (ms²)
    let lf:     Double  // LF 0.04–0.15 Hz (ms²)
    let hf:     Double  // HF 0.15–0.40 Hz (ms²)
    let lfhf:   Double  // LF/HF 比
    let lfnu:   Double  // LF normalized unit (%)
    let hfnu:   Double  // HF normalized unit (%)
}

struct HRVResult {
    let time:      TimeDomainHRV
    let frequency: FrequencyDomainHRV
    let rrIntervals: [Double]
}

// MARK: - Calculator

class HRVCalculator {

    // MARK: Time domain

    func calculateTimeDomain(rrIntervals: [Double]) -> TimeDomainHRV? {
        guard rrIntervals.count >= 4 else { return nil }
        let n = Double(rrIntervals.count)

        // AVNN
        let avnn = rrIntervals.reduce(0, +) / n

        // SDNN
        let variance = rrIntervals.map { pow($0 - avnn, 2) }.reduce(0, +) / n
        let sdnn = sqrt(variance)

        // rMSSD & NN50
        var sumSqDiff = 0.0
        var nn50 = 0
        for i in 1..<rrIntervals.count {
            let diff = rrIntervals[i] - rrIntervals[i-1]
            sumSqDiff += diff * diff
            if abs(diff) > 50 { nn50 += 1 }
        }
        let rmssd = sqrt(sumSqDiff / Double(rrIntervals.count - 1))
        let pnn50 = Double(nn50) / Double(rrIntervals.count - 1) * 100.0

        let bpm = 60_000.0 / avnn

        return TimeDomainHRV(avnn: avnn, sdnn: sdnn, rmssd: rmssd,
                             nn50: nn50, pnn50: pnn50, bpm: bpm)
    }

    // MARK: Frequency domain

    func calculateFrequencyDomain(rrIntervals: [Double],
                                  timestamps: [Double]) -> FrequencyDomainHRV? {
        guard rrIntervals.count >= 16 else { return nil }

        let resampleRate: Double = 4.0  // 4 Hz 再サンプリング

        // ---- 等間隔リサンプリング（線形補間）----
        // RR間隔の累積和でタイムスタンプを再構築
        var rrTimestamps: [Double] = [0]
        for rr in rrIntervals { rrTimestamps.append(rrTimestamps.last! + rr / 1000.0) }

        let duration = rrTimestamps.last!
        let numSamples = Int(duration * resampleRate)
        guard numSamples >= 16 else { return nil }

        var resampled = [Double](repeating: 0, count: numSamples)
        for i in 0..<numSamples {
            let t = Double(i) / resampleRate
            // 線形補間
            guard let idx = rrTimestamps.firstIndex(where: { $0 >= t }), idx > 0 else { continue }
            let t0 = rrTimestamps[idx-1], t1 = rrTimestamps[idx]
            let r0 = rrIntervals[idx-1],  r1 = rrIntervals[idx]
            let ratio = (t - t0) / max(t1 - t0, 1e-9)
            resampled[i] = r0 + ratio * (r1 - r0)
        }

        // ---- ハミング窓 ----
        let N = resampled.count
        var windowed = resampled
        for i in 0..<N {
            let w = 0.54 - 0.46 * cos(2.0 * .pi * Double(i) / Double(N - 1))
            windowed[i] *= w
        }

        // ---- FFT (Accelerate) ----
        // FFTサイズを2の冪に丸める
        let fftSize = nextPowerOfTwo(N)
        var real = windowed + [Double](repeating: 0, count: fftSize - N)
        var imag = [Double](repeating: 0, count: fftSize)

        let log2n = vDSP_Length(log2(Double(fftSize)))
        guard let setup = vDSP_create_fftsetupD(log2n, FFTRadix(kFFTRadix2)) else { return nil }
        defer { vDSP_destroy_fftsetupD(setup) }

        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPDoubleSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                vDSP_fft_zipD(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
            }
        }

        // ---- パワースペクトル ----
        var psd = [Double](repeating: 0, count: fftSize / 2)
        for i in 0..<fftSize/2 {
            psd[i] = (real[i]*real[i] + imag[i]*imag[i]) / Double(fftSize)
        }

        let freqRes = resampleRate / Double(fftSize)

        // 帯域ごとに積算
        var totpwr = 0.0, lf = 0.0, hf = 0.0
        for i in 0..<psd.count {
            let freq = Double(i) * freqRes
            if freq >= 0.003 && freq < 0.40  { totpwr += psd[i] }
            if freq >= 0.04  && freq < 0.15  { lf     += psd[i] }
            if freq >= 0.15  && freq < 0.40  { hf     += psd[i] }
        }

        // スケーリング（ms²）
        let scale = 2.0 / Double(fftSize) * Double(fftSize) / resampleRate
        totpwr *= scale; lf *= scale; hf *= scale

        let lfhf = hf > 0 ? lf / hf : 0
        let lfnu = (lf + hf) > 0 ? lf / (lf + hf) * 100 : 0
        let hfnu = (lf + hf) > 0 ? hf / (lf + hf) * 100 : 0

        return FrequencyDomainHRV(totpwr: totpwr, lf: lf, hf: hf,
                                  lfhf: lfhf, lfnu: lfnu, hfnu: hfnu)
    }

    // MARK: Combined

    func calculate(rrIntervals: [Double], timestamps: [Double]) -> HRVResult? {
        guard let td = calculateTimeDomain(rrIntervals: rrIntervals),
              let fd = calculateFrequencyDomain(rrIntervals: rrIntervals, timestamps: timestamps)
        else { return nil }
        return HRVResult(time: td, frequency: fd, rrIntervals: rrIntervals)
    }

    // MARK: Helpers

    private func nextPowerOfTwo(_ n: Int) -> Int {
        var p = 1
        while p < n { p <<= 1 }
        return p
    }
}
