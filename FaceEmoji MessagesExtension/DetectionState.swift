//
//  DetectionState.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

import Foundation

/// Types of errors that can occur during face detection
enum ErrorType {
    case cameraPermissionDenied
    case noFaceDetected
    case expressionUnclear
}

/// Represents the current state of face detection and emoji generation
enum DetectionState: Equatable {
    case initial          // Camera preview loading, emoji slots empty
    case scanning         // "Hold Still" - camera active, detecting face
    case analyzing        // "Analyzing..." - processing expression
    case results          // Emojis displayed with confidence
    case error(ErrorType) // Error state with specific error type
}

