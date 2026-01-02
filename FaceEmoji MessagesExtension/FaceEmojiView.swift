//
//  FaceEmojiView.swift
//  FaceEmojiMessagesExtension
//
//  Created on $(DATE)
//

import SwiftUI

/// Main SwiftUI view for the FaceEmoji extension
struct FaceEmojiView: View {
    @ObservedObject var viewModel: FaceEmojiViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // Dynamic Island component
            DynamicIslandView(
                state: $viewModel.state,
                emojis: $viewModel.topEmojis,
                faceFirstDetected: $viewModel.faceFirstDetected,
                onEmojiSelected: { emoji in
                    // Handle emoji selection or error retry
                    if case .error(.expressionUnclear) = viewModel.state {
                        // Retry from expression unclear
                        viewModel.retryFromError()
                    } else {
                        viewModel.selectEmoji(emoji)
                    }
                },
                cameraPreview: {
                    CameraPreviewView()
                }
            )
            
            Spacer()
        }
        .background(Color(.systemBackground))
        .onAppear {
            viewModel.start()
        }
        .onDisappear {
            viewModel.stop()
        }
        .onChange(of: CameraPermissionManager.authorizationStatus) { status in
            // Retry if permission was granted
            if status == .authorized, case .error(.cameraPermissionDenied) = viewModel.state {
                viewModel.retryFromError()
            }
        }
    }
}

#Preview {
    FaceEmojiView(viewModel: FaceEmojiViewModel())
}

