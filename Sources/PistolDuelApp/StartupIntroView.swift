import SwiftUI

struct StartupIntroView: View {
    let playIdent: () -> Void
    let onComplete: () -> Void

    @State private var logoOpacity = 0.0
    @State private var logoScale = 0.82
    @State private var hasStarted = false

    var body: some View {
        GeometryReader { geometry in
            Image("LobachuhaSplash")
                .resizable()
                .scaledToFit()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(logoScale)
                .opacity(logoOpacity)
        }
        .background(Color.black)
        .ignoresSafeArea()
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            playIdent()

            withAnimation(.easeOut(duration: 2.5)) {
                logoOpacity = 1
                logoScale = 1
            }
            guard await wait(for: 2.5) else { return }
            guard await wait(for: 1.0) else { return }

            withAnimation(.easeIn(duration: 0.8)) {
                logoOpacity = 0
            }
            guard await wait(for: 0.8), await wait(for: 0.25) else { return }
            onComplete()
        }
    }

    private func wait(for seconds: TimeInterval) async -> Bool {
        do {
            try await Task.sleep(for: .seconds(seconds))
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}
