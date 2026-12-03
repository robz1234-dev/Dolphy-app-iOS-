
import SwiftUI
import AVFoundation
import UIKit

@main
struct DolphyApp: App {
    var body: some Scene {
        WindowGroup {
            DolphyHome()
        }
    }
}

struct DolphyHome: View {
    @State private var flashlight = false
    @State private var vibration = true
    @State private var showAbout = false

    private let blue = Color(red: 0.1, green: 0.55, blue: 1)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.035, blue: 0.07)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 22) {
                        VStack(spacing: 8) {
                            Image(systemName: "fish.fill")
                                .font(.system(size: 65))
                                .foregroundStyle(blue)

                            Text("DOLPHY")
                                .font(.system(size: 34, weight: .black))
                                .tracking(5)
                                .foregroundStyle(.white)

                            Text("YOUR POCKET TOOL")
                                .font(.caption)
                                .tracking(3)
                                .foregroundStyle(.gray)
                        }
                        .padding(.top, 35)

                        HStack {
                            Circle()
                                .fill(.green)
                                .frame(width: 9, height: 9)
                            Text("DOLPHY ONLINE")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                            Spacer()
                            Text("V1.0")
                                .foregroundStyle(.gray)
                        }
                        .padding()
                        .background(.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 15))

                        Text("OUTILS")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        toolCard(
                            "Lampe torche",
                            "Contrôle du flash LED",
                            "flashlight.on.fill",
                            flashlight ? "ÉTEINDRE" : "ALLUMER"
                        ) {
                            toggleFlash()
                        }

                        toolCard(
                            "Vibration",
                            "Retour haptique",
                            "iphone.radiowaves.left.and.right",
                            "TESTER"
                        ) {
                            if vibration {
                                let generator = UINotificationFeedbackGenerator()
                                generator.notificationOccurred(.success)
                            }
                        }

                        toolCard(
                            "Informations",
                            "À propos de Dolphy",
                            "info.circle.fill",
                            "OUVRIR"
                        ) {
                            showAbout = true
                        }

                        HStack {
                            Text("DOLPHY PROJECT")
                                .font(.caption2)
                                .foregroundStyle(.gray)
                            Spacer()
                            Image(systemName: "heart.fill")
                                .foregroundStyle(blue)
                        }
                        .padding(.top, 20)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAbout) {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack(spacing: 20) {
                        Image(systemName: "fish.fill")
                            .font(.system(size: 55))
                            .foregroundStyle(blue)
                        Text("DOLPHY")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                        Text("Version 1.0\nCréé par Roby")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.gray)
                        Button("Fermer") {
                            showAbout = false
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .preferredColorScheme(.dark)
    }

    func toolCard(
        _ title: String,
        _ subtitle: String,
        _ symbol: String,
        _ actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol)
                    .font(.system(size: 25))
                    .foregroundStyle(blue)
                    .frame(width: 45)

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Text(actionTitle)
                    .font(.caption.bold())
                    .foregroundStyle(blue)
            }
            .padding(18)
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    func toggleFlash() {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else { return }

        do {
            try device.lockForConfiguration()

            if flashlight {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: 1.0)
            }

            flashlight.toggle()
            device.unlockForConfiguration()
        } catch {
            print("Erreur lampe : \(error)")
        }
    }
}
