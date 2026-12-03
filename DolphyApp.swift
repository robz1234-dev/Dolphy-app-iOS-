
import SwiftUI
import AVFoundation
import CoreBluetooth

@main
struct DolphyApp: App {
    var body: some Scene {
        WindowGroup {
            DolphyHome()
        }
    }
}

struct DolphyHome: View {
    @State private var selected = "Accueil"
    @State private var torch = false
    @State private var bluetooth = false
    @State private var showInfo = false

    let blue = Color.cyan

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.035, blue: 0.07)
                    .ignoresSafeArea()

                VStack(spacing: 15) {
                    HStack {
                        Image(systemName: "fish.fill")
                            .font(.largeTitle)
                            .foregroundStyle(blue)

                        VStack(alignment: .leading) {
                            Text("DOLPHY")
                                .font(.title.bold())
                                .tracking(3)
                            Text("POCKET TOOL V2.0")
                                .font(.caption2)
                                .foregroundStyle(.gray)
                        }

                        Spacer()

                        Circle()
                            .fill(.green)
                            .frame(width: 10, height: 10)
                    }
                    .foregroundStyle(.white)
                    .padding()

                    ScrollView {
                        VStack(spacing: 14) {
                            if selected == "Accueil" {
                                section("TABLEAU DE BORD")

                                card("Lampe torche",
                                     "Contrôle du flash",
                                     "flashlight.on.fill") {
                                    toggleTorch()
                                }

                                card("Vibration",
                                     "Tester le moteur haptique",
                                     "iphone.radiowaves.left.and.right") {
                                    UINotificationFeedbackGenerator()
                                        .notificationOccurred(.success)
                                }

                                card("Bluetooth",
                                     "État du Bluetooth",
                                     "antenna.radiowaves.left.and.right") {
                                    bluetooth.toggle()
                                }

                                card("Informations",
                                     "À propos de Dolphy",
                                     "info.circle.fill") {
                                    showInfo = true
                                }

                            } else if selected == "Outils" {
                                section("MES OUTILS")

                                card("Lampe torche",
                                     torch ? "Activée" : "Désactivée",
                                     "flashlight.on.fill") {
                                    toggleTorch()
                                }

                                card("Test vibration",
                                     "Retour haptique",
                                     "iphone.gen3.radiowaves.left.and.right") {
                                    UIImpactFeedbackGenerator(
                                        style: .heavy
                                    ).impactOccurred()
                                }

                            } else if selected == "Réglages" {
                                section("PARAMÈTRES")

                                Text("Version 2.0")
                                    .foregroundStyle(.white)

                                Text("Projet créé par Roby")
                                    .foregroundStyle(.gray)

                                Button("Informations") {
                                    showInfo = true
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding()
                    }

                    HStack {
                        tab("Accueil", "house.fill")
                        tab("Outils", "wrench.and.screwdriver.fill")
                        tab("Réglages", "gearshape.fill")
                    }
                    .padding(.vertical, 12)
                    .background(.white.opacity(0.06))
                }
            }
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showInfo) {
                VStack(spacing: 20) {
                    Image(systemName: "fish.fill")
                        .font(.system(size: 60))
                        .foregroundStyle(.cyan)

                    Text("DOLPHY V2.0")
                        .font(.largeTitle.bold())

                    Text("Créé par Roby 🐬")
                    Text("Pocket Tool iOS")

                    Button("Fermer") {
                        showInfo = false
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                .presentationDetents([.medium])
            }
        }
    }

    func section(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .tracking(2)
            .foregroundStyle(.cyan)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func card(
        _ title: String,
        _ subtitle: String,
        _ symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.cyan)
                    .frame(width: 35)

                VStack(alignment: .leading) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundStyle(.cyan)
            }
            .padding()
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    func tab(_ name: String, _ symbol: String) -> some View {
        Button {
            selected = name
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                Text(name).font(.caption2)
            }
            .foregroundStyle(selected == name ? .cyan : .gray)
            .frame(maxWidth: .infinity)
        }
    }

    func toggleTorch() {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else { return }

        do {
            try device.lockForConfiguration()
            if torch {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: 1)
            }
            torch.toggle()
            device.unlockForConfiguration()
        } catch {
            print(error)
        }
    }
}
