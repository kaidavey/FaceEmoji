//
//  MockExpressionDetector.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

#if DEBUG
import Foundation
import Combine
import AVFoundation

/// Mock expression detector for testing UI without camera
class MockExpressionDetector: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var currentExpression: ExpressionResult?
    
    // MARK: - Combine Publishers
    
    let expressionSubject = PassthroughSubject<ExpressionResult, Never>()
    
    // MARK: - Private Properties
    
    private var cancellables = Set<AnyCancellable>()
    private var mockTimer: Timer?
    private let expressionCycle: [Expression] = [.happy, .sad, .surprised, .angry, .neutral]
    private var currentIndex: Int = 0
    private let cycleInterval: TimeInterval = 2.0
    
    // MARK: - Initialization
    
    init() {
        startMockCycle()
    }
    
    // MARK: - Public Methods
    
    func processFrame(_ sampleBuffer: CMSampleBuffer) {
        // Mock detector doesn't process frames
    }
    
    func start() {
        startMockCycle()
    }
    
    func stop() {
        stopMockCycle()
    }
    
    // MARK: - Private Methods
    
    private func startMockCycle() {
        stopMockCycle()
        
        // Emit initial expression
        emitCurrentExpression()
        
        // Cycle through expressions
        mockTimer = Timer.scheduledTimer(withTimeInterval: cycleInterval, repeats: true) { [weak self] _ in
            self?.cycleToNextExpression()
        }
    }
    
    private func stopMockCycle() {
        mockTimer?.invalidate()
        mockTimer = nil
    }
    
    private func cycleToNextExpression() {
        currentIndex = (currentIndex + 1) % expressionCycle.count
        emitCurrentExpression()
    }
    
    private func emitCurrentExpression() {
        let expression = expressionCycle[currentIndex]
        
        // Vary confidence based on expression for realism
        let confidence: Double
        switch expression {
        case .happy:
            confidence = 0.85
        case .sad:
            confidence = 0.75
        case .surprised:
            confidence = 0.80
        case .angry:
            confidence = 0.70
        case .neutral:
            confidence = 0.65
        case .disgusted:
            confidence = 0.60
        case .fearful:
            confidence = 0.55
        }
        
        let result = ExpressionResult(expression: expression, confidence: confidence)
        
        DispatchQueue.main.async { [weak self] in
            self?.currentExpression = result
            self?.expressionSubject.send(result)
        }
    }
    
    deinit {
        stopMockCycle()
    }
}
#endif

