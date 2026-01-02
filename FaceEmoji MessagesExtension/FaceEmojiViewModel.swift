//
//  FaceEmojiViewModel.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

import Foundation
import Combine
import AVFoundation

/// Main view model that coordinates camera, face detection, and emoji mapping
class FaceEmojiViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var state: DetectionState = .initial
    @Published var topEmojis: [(emoji: String, confidence: Double)] = []
    @Published var faceFirstDetected: Bool = false
    
    #if DEBUG
    @Published var isDebugMode: Bool = false
    @Published var debugExpressionValues: [String: Double] = [:]
    @Published var debugFPS: Double = 0.0
    
    private var frameCount: Int = 0
    private var lastFPSCalculation: Date = Date()
    #endif
    
    // MARK: - Components
    
    private let cameraManager = CameraManager()
    private var expressionDetector: Any = FaceExpressionDetector()
    private let emojiMapper = EmojiMapper()
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    private var faceDetectedTimer: Timer?
    private var autoResetTimer: Timer?
    private var noFaceTimer: Timer?
    private var lastFaceDetectionTime: Date?
    private var scanningStartTime: Date?
    
    // State machine timing
    private let faceHoldDuration: TimeInterval = 1.0 // Hold face for 1 second before analyzing
    private let autoResetDuration: TimeInterval = 3.0 // Auto-reset after 3 seconds
    private let noFaceTimeout: TimeInterval = 3.0 // Show error after 3 seconds with no face
    
    // MARK: - Initialization
    
    init() {
        setupPipeline()
    }
    
    /*
    #if DEBUG
    // MARK: - Debug Methods
    
    func toggleDebugMode() {
        isDebugMode.toggle()
        
        // Cancel existing subscriptions
        cancellables.removeAll()
        
        if isDebugMode {
            // Switch to mock detector
            let mockDetector = MockExpressionDetector()
            expressionDetector = mockDetector
            setupMockPipeline(mockDetector)
            cameraManager.stop()
            
            // Reset state for mock mode
            state = .scanning
            topEmojis = []
        } else {
            // Switch back to real detector
            let realDetector = FaceExpressionDetector()
            expressionDetector = realDetector
            setupPipeline()
            
            // Restart camera if needed
            if state == .scanning || state == .initial {
                cameraManager.start()
                if state == .initial {
                    state = .scanning
                }
            }
        }
    }
    #endif
    */
     
    // MARK: - Public Methods
    
    func start() {
        guard state == .initial else { return }
        
        // Check camera permission first
        let permissionStatus = CameraPermissionManager.authorizationStatus
        if permissionStatus != .authorized {
            state = .error(.cameraPermissionDenied)
            return
        }
        
        state = .scanning
        scanningStartTime = Date()
        cameraManager.start()
        
        // Subscribe to camera frames
        #if DEBUG
        if !isDebugMode {
            cameraManager.frameSubject
                .sink { [weak self] sampleBuffer in
                    if let detector = self?.expressionDetector as? FaceExpressionDetector {
                        detector.processFrame(sampleBuffer)
                    }
                }
                .store(in: &cancellables)
        }
        #else
        cameraManager.frameSubject
            .sink { [weak self] sampleBuffer in
                if let detector = self?.expressionDetector as? FaceExpressionDetector {
                    detector.processFrame(sampleBuffer)
                }
            }
            .store(in: &cancellables)
        #endif
        
        // Monitor camera errors
        cameraManager.$error
            .compactMap { $0 }
            .sink { [weak self] error in
                // Handle camera errors if needed
                print("Camera error: \(error.localizedDescription)")
            }
            .store(in: &cancellables)
        
        // Start no face timeout
        startNoFaceTimer()
    }
    
    func stop() {
        cameraManager.stop()
        cancelTimers()
        state = .initial
        topEmojis = []
    }
    
    func selectEmoji(_ emoji: String) {
        // Cancel auto-reset timer
        cancelAutoResetTimer()
        
        // Notify delegate (will be set by MessagesViewController)
        onEmojiSelected?(emoji)
        
        // Reset to scanning state
        resetToScanning()
    }
    
    // Callback for emoji selection (set by MessagesViewController)
    var onEmojiSelected: ((String) -> Void)?
    
    // MARK: - Private Methods
    
    private func setupPipeline() {
        cancellables.removeAll()
        
        guard let detector = expressionDetector as? FaceExpressionDetector else { return }
        
        // Expression detector → Emoji mapper → Update UI
        detector.expressionSubject
            .sink { [weak self] expressionResult in
                self?.handleExpressionDetected(expressionResult)
            }
            .store(in: &cancellables)
        
        // Monitor expression detector state
        detector.$currentExpression
            .sink { [weak self] result in
                self?.handleExpressionUpdate(result)
            }
            .store(in: &cancellables)
        
        // Track FPS in debug mode
        #if DEBUG
        cameraManager.frameSubject
            .sink { [weak self] _ in
                self?.updateFPS()
            }
            .store(in: &cancellables)
        #endif
    }
    
    #if DEBUG
    private func setupMockPipeline(_ mockDetector: MockExpressionDetector) {
        cancellables.removeAll()
        
        // Mock expression detector → Emoji mapper → Update UI
        mockDetector.expressionSubject
            .sink { [weak self] expressionResult in
                self?.handleExpressionDetected(expressionResult)
            }
            .store(in: &cancellables)
        
        // Monitor mock expression detector state
        mockDetector.$currentExpression
            .sink { [weak self] result in
                self?.handleExpressionUpdate(result)
            }
            .store(in: &cancellables)
        
        // Update debug values
        mockDetector.$currentExpression
            .sink { [weak self] result in
                self?.updateDebugValues(result)
            }
            .store(in: &cancellables)
    }
    
    private func updateFPS() {
        frameCount += 1
        let now = Date()
        let elapsed = now.timeIntervalSince(lastFPSCalculation)
        
        if elapsed >= 1.0 {
            debugFPS = Double(frameCount) / elapsed
            frameCount = 0
            lastFPSCalculation = now
        }
    }
    
    private func updateDebugValues(_ result: ExpressionResult?) {
        guard let result = result else {
            debugExpressionValues = [:]
            return
        }
        
        // Update expression values for debug display
        var values: [String: Double] = [:]
        for expression in Expression.allCases {
            if expression == result.expression {
                values[expression.rawValue] = result.confidence
            } else {
                // Show other expressions with lower values for context
                values[expression.rawValue] = Double.random(in: 0.0...0.2)
            }
        }
        debugExpressionValues = values
    }
    #endif
    
    private func handleExpressionUpdate(_ result: ExpressionResult?) {
        guard state == .scanning || state == .error(.noFaceDetected) else { return }
        
        if let result = result {
            // Face detected - cancel no face timer and start hold timer
            cancelNoFaceTimer()
            
            // If we were in error state, transition back to scanning
            if case .error(.noFaceDetected) = state {
                state = .scanning
            }
            
            #if DEBUG
            // In debug mode, update debug values
            updateDebugValues(result)
            #endif
            
            if lastFaceDetectionTime == nil {
                lastFaceDetectionTime = Date()
                startFaceHoldTimer()
                // Signal that face was first detected
                faceFirstDetected = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.faceFirstDetected = false
                }
            } else {
                // Check if face has been held long enough
                if let lastTime = lastFaceDetectionTime,
                   Date().timeIntervalSince(lastTime) >= faceHoldDuration {
                    // Face held long enough - trigger analysis
                    triggerAnalysis(with: result)
                }
            }
        } else {
            // Face lost - cancel timer and reset
            cancelFaceHoldTimer()
            lastFaceDetectionTime = nil
            
            #if DEBUG
            // In debug mode, clear debug values
            if !isDebugMode {
                updateDebugValues(nil)
            }
            #endif
            
            // Restart no face timer if we're scanning (but not in debug mode)
            #if DEBUG
            if state == .scanning && !isDebugMode {
                startNoFaceTimer()
            }
            #else
            if state == .scanning {
                startNoFaceTimer()
            }
            #endif
        }
    }
    
    private func handleExpressionDetected(_ result: ExpressionResult) {
        // This is called when expression is detected via PassthroughSubject
        // Only process if we're in scanning state and face has been held
        guard state == .scanning else { return }
        
        if let lastTime = lastFaceDetectionTime,
           Date().timeIntervalSince(lastTime) >= faceHoldDuration {
            triggerAnalysis(with: result)
        }
    }
    
    private func triggerAnalysis(with result: ExpressionResult) {
        guard state == .scanning else { return }
        
        cancelFaceHoldTimer()
        state = .analyzing
        
        // Map expression to emojis
        let mappedEmojis = emojiMapper.topEmojis(
            for: result.expression,
            confidence: result.confidence
        )
        
        // Check if expression is unclear (all confidences < 0.3)
        if mappedEmojis.allSatisfy({ $0.confidence < 0.3 }) {
            // Show unclear expression error
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.topEmojis = [(emoji: "🤔", confidence: 0.5)]
                self?.state = .error(.expressionUnclear)
            }
        } else {
            // Small delay to show analyzing state
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.topEmojis = mappedEmojis
                self?.state = .results
                self?.startAutoResetTimer()
            }
        }
    }
    
    private func startFaceHoldTimer() {
        cancelFaceHoldTimer()
        
        faceDetectedTimer = Timer.scheduledTimer(withTimeInterval: faceHoldDuration, repeats: false) { [weak self] _ in
            // Timer fired - if we still have a face detected, trigger analysis
            if let self = self,
               let result = (self.expressionDetector as? FaceExpressionDetector)?.currentExpression,
               self.state == .scanning {
                self.triggerAnalysis(with: result)
            }
        }
    }
    
    private func cancelFaceHoldTimer() {
        faceDetectedTimer?.invalidate()
        faceDetectedTimer = nil
    }
    
    private func startAutoResetTimer() {
        cancelAutoResetTimer()
        
        autoResetTimer = Timer.scheduledTimer(withTimeInterval: autoResetDuration, repeats: false) { [weak self] _ in
            self?.resetToScanning()
        }
    }
    
    private func cancelAutoResetTimer() {
        autoResetTimer?.invalidate()
        autoResetTimer = nil
    }
    
    private func resetToScanning() {
        topEmojis = []
        lastFaceDetectionTime = nil
        state = .scanning
    }
    
    private func startNoFaceTimer() {
        cancelNoFaceTimer()
        
        #if DEBUG
        // Don't start no face timer in debug mode
        guard !isDebugMode else { return }
        #endif
        
        noFaceTimer = Timer.scheduledTimer(withTimeInterval: noFaceTimeout, repeats: false) { [weak self] _ in
            guard let self = self, self.state == .scanning else { return }
            // No face detected after timeout
            self.state = .error(.noFaceDetected)
        }
    }
    
    private func cancelNoFaceTimer() {
        noFaceTimer?.invalidate()
        noFaceTimer = nil
    }
    
    private func cancelTimers() {
        cancelFaceHoldTimer()
        cancelAutoResetTimer()
        cancelNoFaceTimer()
    }
    
    func retryFromError() {
        if case .error = state {
            state = .scanning
            scanningStartTime = Date()
            startNoFaceTimer()
        }
    }
}

