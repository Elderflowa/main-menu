import SwiftUI
import UIKit

/// Shows Main Menu full screen on a connected monitor or AirPlay display.
final class ExternalSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let model = AppModel.shared
        windowScene.screen.overscanCompensation = .none
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: ExternalRoot().environmentObject(model))
        window.isHidden = false
        self.window = window
        model.externalConnected = true
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        AppModel.shared.externalConnected = false
    }
}

/// Sizes the UI for the display's height (393 pt is the design height) without stretching it.
struct ExternalRoot: View {
    var body: some View {
        GeometryReader { geo in
            MainContent()
                .environment(\.u, max(geo.size.height, 1) / 393)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Theme.bg)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}
