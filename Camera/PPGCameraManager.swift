import AVFoundation
import Combine
import UIKit

class PPGCameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {

    // MARK: - Published
    @Published var ppgValue: Double = 0
    @Published var isRunning: Bool = false
    @Published var errorMessage: String?

    // MARK: - Internal buffers
    private(set) var ppgSignal: [Double] = []
    private(set) var timestamps: [Double] = []

    // MARK: - AVFoundation
    private let captureSession = AVCaptureSession()
    private var captureDevice: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "com.hrv.session")

    // MARK: - Setup

    func requestPermissionAndStart() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            if granted {
                self.sessionQueue.async { self.setupSession() }
            } else {
                DispatchQueue.main.async {
                    self.errorMessage = "カメラのアクセス許可が必要です。設定から許可してください。"
                }
            }
        }
    }

    private func setupSession() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .low // 低解像度で十分（輝度のみ必要）

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                   for: .video,
                                                   position: .back) else {
            DispatchQueue.main.async { self.errorMessage = "カメラが見つかりません" }
            return
        }
        captureDevice = device

        do {
            try device.lockForConfiguration()
            // 30fps固定
            let fps30 = CMTimeMake(value: 1, timescale: 30)
            device.activeVideoMinFrameDuration = fps30
            device.activeVideoMaxFrameDuration = fps30
            // LEDフラッシュ最大輝度でオン
            if device.hasTorch {
                try device.setTorchModeOn(level: 1.0)
            }
            device.unlockForConfiguration()
        } catch {
            DispatchQueue.main.async { self.errorMessage = "カメラ設定エラー: \(error.localizedDescription)" }
            return
        }

        guard let input = try? AVCaptureDeviceInput(device: device) else { return }
        if captureSession.canAddInput(input) { captureSession.addInput(input) }

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "com.hrv.frames"))
        if captureSession.canAddOutput(output) { captureSession.addOutput(output) }

        captureSession.commitConfiguration()
        captureSession.startRunning()

        DispatchQueue.main.async { self.isRunning = true }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if let device = self.captureDevice, device.hasTorch {
                try? device.lockForConfiguration()
                device.torchMode = .off
                device.unlockForConfiguration()
            }
            self.captureSession.stopRunning()
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    func reset() {
        ppgSignal.removeAll()
        timestamps.removeAll()
    }

    // MARK: - Frame capture

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width  = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)

        // 中央 ROI 64×64px の赤チャンネル平均
        let roiSize = 64
        let startX = max(0, (width  - roiSize) / 2)
        let startY = max(0, (height - roiSize) / 2)

        var redSum: Double = 0
        let count = roiSize * roiSize

        for y in startY..<(startY + roiSize) {
            for x in startX..<(startX + roiSize) {
                let offset = y * bytesPerRow + x * 4
                // BGRA → index+2 が R
                redSum += Double(buffer[offset + 2])
            }
        }

        let avgRed = redSum / Double(count)
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.ppgSignal.append(avgRed)
            self.timestamps.append(timestamp)
            self.ppgValue = avgRed
        }
    }
}
