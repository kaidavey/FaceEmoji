//
//  CameraManager.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

import Foundation
import AVFoundation
import Combine

/// Manages camera capture and provides frames via Combine
class CameraManager: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var isRunning: Bool = false
    @Published var error: Error?
    
    // MARK: - Combine Publishers
    
    /// PassthroughSubject for camera frames
    let frameSubject = PassthroughSubject<CMSampleBuffer, Never>()
    
    // MARK: - Private Properties
    
    private var captureSession: AVCaptureSession?
    private var videoOutput: AVCaptureVideoDataOutput?
    private let cameraQueue = DispatchQueue(label: "com.faceemoji.camera", qos: .userInitiated)
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Public Methods
    
    func start() {
        guard !isRunning else { return }
        
        cameraQueue.async { [weak self] in
            self?.setupCamera()
        }
    }
    
    func stop() {
        guard isRunning else { return }
        
        cameraQueue.async { [weak self] in
            guard let self = self else { return }
            self.captureSession?.stopRunning()
            
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func setupCamera() {
        let session = AVCaptureSession()
        session.sessionPreset = .low
        
        guard let frontCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            DispatchQueue.main.async {
                self.error = CameraError.cameraUnavailable
            }
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: frontCamera)
            
            if session.canAddInput(input) {
                session.addInput(input)
            } else {
                DispatchQueue.main.async {
                    self.error = CameraError.cannotAddInput
                }
                return
            }
            
            // Configure camera for low latency
            if frontCamera.isFocusModeSupported(.continuousAutoFocus) {
                try frontCamera.lockForConfiguration()
                frontCamera.focusMode = .continuousAutoFocus
                frontCamera.unlockForConfiguration()
            }
            
            // Setup video output for frame capture
            let output = AVCaptureVideoDataOutput()
            output.setSampleBufferDelegate(self, queue: cameraQueue)
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            
            if session.canAddOutput(output) {
                session.addOutput(output)
                self.videoOutput = output
            } else {
                DispatchQueue.main.async {
                    self.error = CameraError.cannotAddOutput
                }
                return
            }
            
            self.captureSession = session
            session.startRunning()
            
            DispatchQueue.main.async {
                self.isRunning = true
            }
        } catch {
            DispatchQueue.main.async {
                self.error = error
            }
        }
    }
    
    deinit {
        stop()
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        frameSubject.send(sampleBuffer)
    }
}

// MARK: - Camera Errors

enum CameraError: LocalizedError {
    case cameraUnavailable
    case cannotAddInput
    case cannotAddOutput
    
    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            return "Front camera is not available"
        case .cannotAddInput:
            return "Could not add camera input"
        case .cannotAddOutput:
            return "Could not add video output"
        }
    }
}

