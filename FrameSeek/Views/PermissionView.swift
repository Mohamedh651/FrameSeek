import SwiftUI
import UIKit
import Photos

struct PermissionView: View {
    @EnvironmentObject private var appModel: AppModel

    private var isDeniedOrRestricted: Bool {
        appModel.authorizationStatus == .denied || appModel.authorizationStatus == .restricted
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            Text("Find any photo\njust by describing it")
                .font(.title.bold())
                .multilineTextAlignment(.center)

            Text("FrameSeek searches your camera roll entirely on your device using on-device AI — your photos never leave your phone.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            if isDeniedOrRestricted {
                Text("Photo access was denied. Enable it in Settings to use FrameSeek.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button("Allow Photo Access") {
                    Task { await appModel.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Spacer()
        }
        .padding()
    }
}
