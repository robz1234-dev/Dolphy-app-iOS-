
import SwiftUI
import AVFoundation
import CoreBluetooth
import Foundation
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
    @State private var selected = "Accueil"
    @State private var torch = false
    @State private var bluetooth = false
    @State private var showInfo = false

    @State private var tvIP = ""
    @State private var tvStatus = "Non connecté"
    @State private var tvSocket: URLSessionWebSocketTask?

    let blue = Color.cyan

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.035, blue: 0.07)
                    .ignoresSafeArea()

                VStack(spacing: 15) {
                    header

                    ScrollView {
                        VStack(spacing: 14) {
                            if selected == "Accueil" {
                                homeScreen
                            } else if selected == "Outils" {
                                toolsScreen
                            } else if selected == "TV" {
                                tvScreen
                            } else {
                                settingsScreen
                            }
                        }
                        .padding()
                    }

                    bottomBar
                }
            }
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showInfo) {
                infoScreen
            }
        }
    }

    var header: some View {
        HStack {
            Image(systemName: "fish.fill")
                .font(.largeTitle)
                .foregroundStyle(blue)

            VStack(alignment: .leading) {
                Text("DOLPHY")
                    .font(.title.bold())
                    .tracking(3)

                Text("POCKET TOOL V3.0")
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
    }

    var homeScreen: some View {
        Group {
            section("TABLEAU DE BORD")

            card("Lampe torche", torch ? "Activée" : "Contrôle du flash",
                 "flashlight.on.fill") {
                toggleTorch()
            }

            card("Vibration", "Tester le moteur haptique",
                 "iphone.radiowaves.left.and.right") {
                UINotificationFeedbackGenerator()
                    .notificationOccurred(.success)
            }

            card("Bluetooth", bluetooth ? "Mode démo activé" : "Mode démo désactivé",
                 "antenna.radiowaves.left.and.right") {
                bluetooth.toggle()
            }

            card("Télécommande TV", "Contrôler ta Samsung",
                 "tv.fill") {
                selected = "TV"
            }

            card("Informations", "À propos de Dolphy",
                 "info.circle.fill") {
                showInfo = true
            }
        }
    }

    var toolsScreen: some View {
        Group {
            section("MES OUTILS")

            card("Lampe torche", torch ? "Activée" : "Désactivée",
                 "flashlight.on.fill") {
                toggleTorch()
            }

            card("Test vibration", "Retour haptique",
                 "iphone.gen3.radiowaves.left.and.right") {
                UIImpactFeedbackGenerator(style: .heavy)
                    .impactOccurred()
            }

            card("Télécommande Samsung", "Ouvrir la télécommande",
                 "tv.fill") {
                selected = "TV"
            }
        }
    }

    var tvScreen: some View {
        Group {
            section("SAMSUNG TV")

            VStack(spacing: 15) {
                Image(systemName: "tv.fill")
                    .font(.system(size: 55))
                    .foregroundStyle(.cyan)

                Text("DOLPHY TV REMOTE")
                    .font(.title2.bold())
                    .foregroundStyle(.white)

                Text("Entre l'adresse IP de ta télévision.")
                    .font(.caption)
                    .foregroundStyle(.gray)

                TextField("Exemple : 192.168.1.25", text: $tvIP)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Button {
                    connectTV()
                } label: {
                    Label("Connecter la TV", systemImage: "wifi")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Text(tvStatus)
                    .font(.caption)
                    .foregroundStyle(.cyan)

                Divider()
                    .overlay(.white.opacity(0.2))

                Text("TÉLÉCOMMANDE")
                    .font(.caption.bold())
                    .tracking(2)
                    .foregroundStyle(.cyan)

                Button {
                    sendTVKey("KEY_POWER")
                } label: {
                    Label("Marche / veille", systemImage: "power")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.red.opacity(0.8))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                HStack {
                    remoteButton("KEY_VOLDOWN", "minus")
                    remoteButton("KEY_MUTE", "speaker.slash.fill")
                    remoteButton("KEY_VOLUP", "plus")
                }

                remoteButton("KEY_HOME", "house.fill", title: "Accueil TV")

                VStack(spacing: 8) {
                    remoteButton("KEY_UP", "chevron.up")

                    HStack {
                        remoteButton("KEY_LEFT", "chevron.left")

                        remoteButton("KEY_ENTER", "checkmark",
                                     title: "OK")

                        remoteButton("KEY_RIGHT", "chevron.right")
                    }

                    remoteButton("KEY_DOWN", "chevron.down")
                }

                remoteButton("KEY_RETURN", "arrow.uturn.backward",
                             title: "Retour")
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }

    var settingsScreen: some View {
        Group {
            section("PARAMÈTRES")

            Text("Dolphy V3.0")
                .foregroundStyle(.white)

            Text("Projet créé par Roby 🐬")
                .foregroundStyle(.gray)

            Button("Informations") {
                showInfo = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    var bottomBar: some View {
        HStack {
            tab("Accueil", "house.fill")
            tab("Outils", "wrench.and.screwdriver.fill")
            tab("TV", "tv.fill")
            tab("Réglages", "gearshape.fill")
        }
        .padding(.vertical, 12)
        .background(.white.opacity(0.06))
    }

    var infoScreen: some View {
        VStack(spacing: 20) {
            Image(systemName: "fish.fill")
                .font(.system(size: 60))
                .foregroundStyle(.cyan)

            Text("DOLPHY V3.0")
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
        .preferredColorScheme(.dark)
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

    func remoteButton(
        _ key: String,
        _ symbol: String,
        title: String? = nil
    ) -> some View {
        Button {
            sendTVKey(key)
        } label: {
            HStack {
                Image(systemName: symbol)
                if let title = title {
                    Text(title)
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(13)
            .background(.white.opacity(0.09))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    func toggleTorch() {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else {
            return
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if torch {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: 1)
            }

            torch.toggle()
        } catch {
            print("Erreur lampe : \(error)")
        }
    }

    func connectTV() {
        let address = tvIP.trimmingCharacters(in: .whitespaces)

        guard !address.isEmpty else {
            tvStatus = "Entre l'adresse IP de ta TV."
            return
        }

        var components = URLComponents()
        components.scheme = "ws"
        components.host = address
        components.port = 8001
        components.path = "/api/v2/channels/samsung.remote.control"

        let appName = Data("Dolphy".utf8).base64EncodedString()
        components.queryItems = [
            URLQueryItem(name: "name", value: appName)
        ]

        guard let url = components.url else {
            tvStatus = "Adresse IP invalide."
            return
        }

        tvSocket?.cancel(with: .goingAway, reason: nil)

        let task = URLSession.shared.webSocketTask(with: url)
        tvSocket = task
        task.resume()

        tvStatus = "Connexion demandée. Accepte sur la TV si elle le demande."
    }

    func sendTVKey(_ key: String) {
        guard let socket = tvSocket else {
            tvStatus = "Connecte d'abord ta TV."
            return
        }

        let message: [String: Any] = [
            "method": "ms.remote.control",
            "params": [
                "Cmd": "Click",
                "DataOfCmd": key,
                "Option": "false",
                "TypeOfRemote": "SendRemoteKey"
            ]
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: message)

            guard let json = String(data: data, encoding: .utf8) else {
                tvStatus = "Erreur de préparation."
                return
            }

            Task {
                do {
                    try await socket.send(.string(json))
                    await MainActor.run {
                        tvStatus = "Commande envoyée : \(key)"
                    }
                } catch {
                    await MainActor.run {
                        tvStatus = "Erreur d'envoi. Vérifie la connexion."
                    }
                }
            }
        } catch {
            tvStatus = "Erreur de commande."
        }
    }
}
 