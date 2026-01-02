//
//  DebugOverlayView.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

#if DEBUG
import SwiftUI

/// Debug overlay showing expression values, FPS, and current state
struct DebugOverlayView: View {
    let expressionValues: [String: Double]
    let detectionFPS: Double
    let currentState: DetectionState
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // State name
            Text("State: \(stateName)")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white)
            
            // FPS counter
            Text("FPS: \(String(format: "%.1f", detectionFPS))")
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
            
            Divider()
                .background(Color.white.opacity(0.3))
            
            // Expression values
            Text("Expressions:")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
            
            ForEach(Array(expressionValues.keys.sorted()), id: \.self) { key in
                HStack {
                    Text(key)
                        .font(.system(size: 8))
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text(String(format: "%.2f", expressionValues[key] ?? 0.0))
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                }
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.75))
        .cornerRadius(8)
        .padding(8)
    }
    
    private var stateName: String {
        switch currentState {
        case .initial:
            return "Initial"
        case .scanning:
            return "Scanning"
        case .analyzing:
            return "Analyzing"
        case .results:
            return "Results"
        case .error(let errorType):
            switch errorType {
            case .cameraPermissionDenied:
                return "Error: Camera"
            case .noFaceDetected:
                return "Error: No Face"
            case .expressionUnclear:
                return "Error: Unclear"
            }
        }
    }
}

#Preview {
    ZStack {
        Color.gray
        DebugOverlayView(
            expressionValues: [
                "Happy": 0.72,
                "Sad": 0.10,
                "Surprised": 0.05,
                "Angry": 0.03,
                "Neutral": 0.10
            ],
            detectionFPS: 9.5,
            currentState: .scanning
        )
    }
}
#endif

