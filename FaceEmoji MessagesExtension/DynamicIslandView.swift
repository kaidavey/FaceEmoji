//
//  DynamicIslandView.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

import SwiftUI

/// Dynamic Island-style UI component for face detection and emoji selection
struct DynamicIslandView<CameraPreview: View>: View {
    @Binding var state: DetectionState
    @Binding var emojis: [(emoji: String, confidence: Double)]
    @Binding var faceFirstDetected: Bool
    var onEmojiSelected: (String) -> Void
    var cameraPreview: () -> CameraPreview
    
    #if DEBUG
    var onToggleDebug: (() -> Void)?
    var debugExpressionValues: [String: Double] = [:]
    var debugFPS: Double = 0.0
    var isDebugMode: Bool = false
    #endif
    
    @State private var isAnimating = false
    @State private var dashPhase: CGFloat = 0
    @State private var pressedEmojiIndex: Int? = nil
    @State private var emojiScale: [Int: CGFloat] = [:]
    @State private var previousState: DetectionState = .initial
    @State private var previousEmojis: [(emoji: String, confidence: Double)] = []
    @State private var emojiAppearanceDelays: [Int: Bool] = [:]
    
    // Timer for dash phase animation
    @State private var dashTimer: Timer?
    
    #if DEBUG
    // Triple tap gesture state
    @State private var tapCount: Int = 0
    @State private var lastTapTime: Date = Date()
    #endif
    
    var body: some View {
        VStack(spacing: 0) {
            // Status text and progress indicator
            HStack {
                statusText
                Spacer()
                if state == .analyzing {
                    progressIndicator
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            
            // Main pill container
            HStack(spacing: 16) {
                // Camera preview on the left
                cameraPreviewArea
                
                // Emoji slots on the right
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { index in
                        emojiSlot(at: index)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 40)
                    .fill(Color.black)
            )
            .shadow(color: Color.black.opacity(0.3), radius: 10, x: 0, y: 5)
            #if DEBUG
            .onTapGesture(count: 3) {
                onToggleDebug?()
            }
            #endif
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .overlay(
            #if DEBUG
            Group {
                if isDebugMode {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            DebugOverlayView(
                                expressionValues: debugExpressionValues,
                                detectionFPS: debugFPS,
                                currentState: state
                            )
                        }
                    }
                }
            }
            #endif
        )
        .onAppear {
            startDashAnimation()
        }
        .onDisappear {
            stopDashAnimation()
        }
        .onChange(of: state) { newState in
            handleStateChange(from: previousState, to: newState)
            previousState = newState
        }
        .onChange(of: emojis) { newEmojis in
            handleEmojisChange(from: previousEmojis, to: newEmojis)
            previousEmojis = newEmojis
        }
        .onChange(of: faceFirstDetected) { detected in
            if detected {
                hapticLight()
            }
        }
    }
    
    // MARK: - Camera Preview Area
    
    private var cameraPreviewArea: some View {
        Group {
            if case .error(.cameraPermissionDenied) = state {
                // Camera permission error
                VStack(spacing: 3) {
                    Text("Camera access needed")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    
                    Button(action: {
                        CameraPermissionManager.openSettings()
                    }) {
                        Text("Settings")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.blue)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
                .frame(width: 50, height: 50)
                .background(Color.black.opacity(0.6))
                .clipShape(Circle())
            } else if case .error(.noFaceDetected) = state {
                // No face detected - show guide outline
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.3), lineWidth: 2)
                        .frame(width: 50, height: 50)
                    
                    // Guide outline for face position
                    Circle()
                        .stroke(Color.white.opacity(0.5), lineWidth: 1.5)
                        .frame(width: 40, height: 40)
                        .overlay(
                            // Face guide indicators
                            VStack(spacing: 2) {
                                Circle()
                                    .fill(Color.white.opacity(0.6))
                                    .frame(width: 3, height: 3)
                                Spacer()
                                Circle()
                                    .fill(Color.white.opacity(0.6))
                                    .frame(width: 3, height: 3)
                            }
                            .padding(.vertical, 8)
                        )
                }
            } else {
                // Normal camera preview
                cameraPreview()
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 2)
                    )
            }
        }
    }
    
    // MARK: - Status Text
    
    private var statusText: some View {
        Text(statusMessage)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.secondary)
            .opacity(state == previousState ? 1.0 : 0.0)
            .animation(.easeInOut(duration: 0.3), value: state)
            .overlay(
                Text(statusMessage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .opacity(state == previousState ? 0.0 : 1.0)
                    .animation(.easeInOut(duration: 0.3), value: state)
            )
    }
    
    private var statusMessage: String {
        switch state {
        case .initial:
            return "Initializing..."
        case .scanning:
            return "Hold Still"
        case .analyzing:
            return "Analyzing..."
        case .results:
            return "Tap an emoji"
        case .error(let errorType):
            switch errorType {
            case .cameraPermissionDenied:
                return "Camera access needed"
            case .noFaceDetected:
                return "Move face into view"
            case .expressionUnclear:
                return "Try a clearer expression"
            }
        }
    }
    
    // MARK: - Progress Indicator
    
    private var progressIndicator: some View {
        HStack(spacing: 6) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .secondary))
                .scaleEffect(0.8)
            Text("In Progress")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Emoji Slot
    
    private func emojiSlot(at index: Int) -> some View {
        Group {
            if index < emojis.count {
                // Emoji with confidence-based border
                Button(action: {
                    // Only allow selection if not in error state (except expression unclear)
                    if case .error(.expressionUnclear) = state {
                        // Allow retry from expression unclear
                        hapticSuccess()
                        onEmojiSelected(emojis[index].emoji)
                        return
                    }
                    if case .error = state {
                        return
                    }
                    hapticSuccess()
                    onEmojiSelected(emojis[index].emoji)
                }) {
                    VStack(spacing: 0) {
                        Text(emojis[index].emoji)
                            .font(.system(size: case .error(.expressionUnclear) = state && index == 0 ? 24 : 32))
                        
                        // Show error message for expression unclear
                        if case .error(.expressionUnclear) = state, index == 0 {
                            Text("Try a clearer expression")
                                .font(.system(size: 6, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .frame(width: 50)
                                .padding(.top, 2)
                        }
                    }
                    .frame(width: 50, height: 50)
                    .background(Color.clear)
                    .scaleEffect(emojiScale[index] ?? (emojiAppearanceDelays[index] == true ? 1.0 : 0.5))
                    .opacity(emojiAppearanceDelays[index] == true ? 1.0 : 0.0)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                borderColor(for: emojis[index].confidence),
                                style: animatedBorderStyle(for: emojis[index].confidence),
                                lineWidth: borderWidth(for: emojis[index].confidence)
                            )
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .disabled({
                    if case .error(.expressionUnclear) = state {
                        return false // Allow interaction for retry
                    }
                    if case .error = state {
                        return true // Disable for other errors
                    }
                    return false // Normal state
                }())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            if case .error = state { return }
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) {
                                emojiScale[index] = 0.9
                            }
                        }
                        .onEnded { _ in
                            if case .error = state { return }
                            // Bounce animation: scale to 1.1 then back to 1.0
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                emojiScale[index] = 1.1
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                    emojiScale[index] = 1.0
                                }
                            }
                        }
                )
            } else {
                // Placeholder circle
                Circle()
                    .fill(Color.clear)
                    .frame(width: 50, height: 50)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                Color.white.opacity(0.3),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4], dashPhase: dashPhase)
                            )
                    )
            }
        }
    }
    
    // MARK: - Border Styling Helpers
    
    private func borderColor(for confidence: Double) -> Color {
        if confidence >= 0.8 {
            return Color.white
        } else if confidence >= 0.5 {
            return Color.white.opacity(0.8)
        } else {
            return Color.white.opacity(0.5)
        }
    }
    
    private func borderStyle(for confidence: Double) -> StrokeStyle {
        if confidence < 0.5 {
            return StrokeStyle(lineWidth: borderWidth(for: confidence), dash: [4, 4])
        } else {
            return StrokeStyle(lineWidth: borderWidth(for: confidence))
        }
    }
    
    private func animatedBorderStyle(for confidence: Double) -> StrokeStyle {
        if confidence < 0.5 {
            return StrokeStyle(lineWidth: borderWidth(for: confidence), dash: [4, 4], dashPhase: dashPhase)
        } else {
            return StrokeStyle(lineWidth: borderWidth(for: confidence))
        }
    }
    
    private func borderWidth(for confidence: Double) -> CGFloat {
        if confidence >= 0.8 {
            return 3.0
        } else if confidence >= 0.5 {
            return 2.0
        } else {
            return 1.0
        }
    }
    
    // MARK: - Animation Helpers
    
    private func startDashAnimation() {
        dashTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            withAnimation(.linear(duration: 0.05)) {
                dashPhase += 1.0
                if dashPhase > 8.0 {
                    dashPhase = 0.0
                }
            }
        }
    }
    
    private func stopDashAnimation() {
        dashTimer?.invalidate()
        dashTimer = nil
    }
    
    private func handleStateChange(from oldState: DetectionState, to newState: DetectionState) {
        // Handle state transition animations
        if newState == .results && oldState != .results {
            // Emojis are about to appear - trigger haptic
            hapticMedium()
        }
    }
    
    private func handleEmojisChange(from oldEmojis: [(emoji: String, confidence: Double)], to newEmojis: [(emoji: String, confidence: Double)]) {
        // Reset appearance delays when emojis change
        if newEmojis.count != oldEmojis.count {
            emojiAppearanceDelays = [:]
            emojiScale = [:]
            
            // Animate emoji appearance with staggered delays
            for (index, _) in newEmojis.enumerated() {
                let delay = Double(index) * 0.1
                
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                        emojiAppearanceDelays[index] = true
                        emojiScale[index] = 1.0
                    }
                }
            }
            
            // Trigger haptic when emojis appear
            if !newEmojis.isEmpty {
                hapticMedium()
            }
        }
    }
    
    // MARK: - Haptic Feedback
    
    private func hapticLight() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    private func hapticMedium() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }
    
    private func hapticSuccess() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }
}

// MARK: - Preview

#Preview {
    struct PreviewWrapper: View {
        @State private var state: DetectionState = .scanning
        @State private var emojis: [(emoji: String, confidence: Double)] = []
        @State private var faceFirstDetected: Bool = false
        
        var body: some View {
            VStack {
                DynamicIslandView(
                    state: $state,
                    emojis: $emojis,
                    faceFirstDetected: $faceFirstDetected,
                    onEmojiSelected: { emoji in
                        print("Selected: \(emoji)")
                    },
                    cameraPreview: {
                        Circle()
                            .fill(Color.blue.opacity(0.3))
                            .frame(width: 50, height: 50)
                    }
                    #if DEBUG
                    ,
                    onToggleDebug: {
                        print("Debug toggled")
                    },
                    debugExpressionValues: [
                        "Happy": 0.72,
                        "Sad": 0.10,
                        "Surprised": 0.05
                    ],
                    debugFPS: 9.5,
                    isDebugMode: false
                    #endif
                )
                Spacer()
            }
            .background(Color(.systemBackground))
            .onAppear {
                // Simulate state changes
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    state = .analyzing
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    state = .results
                    emojis = [
                        (emoji: "😊", confidence: 0.92),
                        (emoji: "😄", confidence: 0.75),
                        (emoji: "🙂", confidence: 0.45)
                    ]
                }
            }
        }
    }
    
    return PreviewWrapper()
}

