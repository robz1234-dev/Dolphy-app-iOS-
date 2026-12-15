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

// MARK: - Bluetooth

struct NearbyBluetoothDevice: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
}

@MainActor
final class BluetoothScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var stateText = "Bluetooth non démarré"
    @Published private(set) var devices: [NearbyBluetoothDevice] = []
    @Published private(set) var isScanning = false

    private var central: CBCentralManager?

    func start() {
        guard central == nil else {
            if central?.state == .poweredOn { scan() }
            return
        }
        central = CBCentralManager(delegate: self, queue: .main)
        stateText = "Vérification du Bluetooth…"
    }

    func stop() {
        central?.stopScan()
        isScanning = false
        stateText = "Recherche arrêtée"
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "Bluetooth prêt"
            scan()
        case .poweredOff:
            stateText = "Bluetooth désactivé sur l’iPhone"
            isScanning = false
        case .unauthorized:
            stateText = "Autorisation Bluetooth refusée"
            isScanning = false
        case .unsupported:
            stateText = "Bluetooth LE non pris en charge"
            isScanning = false
        case .resetting:
            stateText = "Bluetooth redémarre…"
        case .unknown:
            stateText = "État Bluetooth inconnu"
        @unknown default:
            stateText = "État Bluetooth indisponible"
        }
    }

    private func scan() {
        guard central?.state == .poweredOn else { return }
        devices.removeAll()
        central?.scanForPeripherals(withServices: nil,
                                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        stateText = "Recherche des appareils Bluetooth LE…"
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let deviceName = peripheral.name
            ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? "Appareil sans nom"
        let item = NearbyBluetoothDevice(id: peripheral.identifier,
                                         name: deviceName,
                                         rssi: RSSI.intValue)
        if let index = devices.firstIndex(where: { $0.id == item.id }) {
            devices[index] = item
        } else {
            devices.append(item)
        }
        devices.sort { $0.rssi > $1.rssi }
    }
}

// MARK: - Samsung TV remote

@MainActor
final class SamsungRemote: ObservableObject {
    @Published var ipAddress = ""
    @Published private(set) var status = "Non connecté"
    @Published private(set) var isConnected = false

    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?

    func connect() {
        let address = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            status = "Saisis l’adresse IP de la télévision."
            return
        }

        var components = URLComponents()
        components.scheme = "ws"
        components.host = address
        components.port = 8001
        components.path = "/api/v2/channels/samsung.remote.control"
        components.queryItems = [
            URLQueryItem(name: "name",
                         value: Data("Dolphy".utf8).base64EncodedString())
        ]

        guard let url = components.url else {
            status = "Adresse IP invalide."
            return
        }

        disconnect(updateStatus: false)
        let newSession = URLSession(configuration: .default)
        session = newSession
        let newSocket = newSession.webSocketTask(with: url)
        socket = newSocket
        status = "Connexion en cours… Accepte la demande sur la TV si elle apparaît."
        newSocket.resume()
        listen(on: newSocket)
    }

    func disconnect(updateStatus: Bool = true) {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        isConnected = false
        if updateStatus { status = "Déconnecté" }
    }

    private func listen(on task: URLSessionWebSocketTask) {
        task.receive { [weak self, weak task] result in
            Task { @MainActor in
                guard let self, let task, self.socket === task else { return }
                switch result {
                case .success:
                    self.isConnected = true
                    self.status = "TV connectée"
                    self.listen(on: task)
                case .failure:
                    self.isConnected = false
                    self.status = "Connexion interrompue. Vérifie la TV et son adresse IP."
                }
            }
        }
    }

    // Bouton universel principal : utilise la connexion réseau Samsung.
    // L’IR externe sera activé via le SDK du modèle d’adaptateur choisi.
    func powerTV() {
        sendKey("KEY_POWER")
    }

    func sendKey(_ key: String) {
        guard let socket else {
            status = "Connecte d’abord la télévision."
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
                status = "Impossible de préparer la commande."
                return
            }
            socket.send(.string(json)) { [weak self] error in
                Task { @MainActor in
                    if let error {
                        self?.isConnected = false
                        self?.status = "Échec de l’envoi : \(error.localizedDescription)"
                    } else {
                        self?.status = "Commande envoyée : \(key)"
                    }
                }
            }
        } catch {
            status = "Erreur de commande : \(error.localizedDescription)"
        }
    }
}

// MARK: - Main interface

struct DolphyHome: View {
    @State private var selected = "Accueil"
    @State private var torchEnabled = false
    @State private var torchError: String?
    @State private var showInfo = false
    @StateObject private var bluetooth = BluetoothScanner()
    @StateObject private var tv = SamsungRemote()

    private let blue = Color.cyan

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.035, blue: 0.07).ignoresSafeArea()
                VStack(spacing: 12) {
                    header
                    ScrollView {
                        VStack(spacing: 14) {
                            switch selected {
                            case "Accueil": homeScreen
                            case "Outils": toolsScreen
                            case "TV": tvScreen
                            default: settingsScreen
                            }
                        }
                        .padding()
                    }
                    bottomBar
                }
            }
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showInfo) { infoScreen }
            .onDisappear {
                // La recherche Bluetooth est arrêtée lorsque l’écran quitte la vue.
                bluetooth.stop()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "fish.fill")
                .font(.largeTitle)
                .foregroundStyle(blue)
            VStack(alignment: .leading) {
                Text("DOLPHY").font(.title.bold()).tracking(3)
                Text("POCKET TOOL V3.0")
                    .font(.caption2).foregroundStyle(.gray)
            }
            Spacer()
            Circle().fill(.green).frame(width: 10, height: 10)
                .accessibilityLabel("Application active")
        }
        .foregroundStyle(.white)
        .padding()
    }

    private var homeScreen: some View {
        Group {
            section("TABLEAU DE BORD")
            card("Lampe torche", torchEnabled ? "Activée" : "Désactivée",
                 "flashlight.on.fill") { toggleTorch() }
            card("Vibration", "Tester le retour haptique",
                 "iphone.radiowaves.left.and.right") { testHaptics() }
            card("Bluetooth", bluetooth.stateText,
                 "antenna.radiowaves.left.and.right") {
                selected = "Outils"
                bluetooth.start()
            }
            card("Télécommande TV", "Télécommande Samsung",
                 "tv.fill") { selected = "TV" }
            card("Informations", "À propos de Dolphy",
                 "info.circle.fill") { showInfo = true }
            if let torchError {
                Text(torchError).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private var toolsScreen: some View {
        Group {
            section("MES OUTILS")
            card("Lampe torche", torchEnabled ? "Éteindre" : "Allumer",
                 "flashlight.on.fill") { toggleTorch() }
            card("Test vibration", "Retour haptique",
                 "iphone.gen3.radiowaves.left.and.right") { testHaptics() }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Scanner Bluetooth").font(.headline)
                    Spacer()
                    Button(bluetooth.isScanning ? "Arrêter" : "Scanner") {
                        if bluetooth.isScanning { bluetooth.stop() }
                        else { bluetooth.start() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                Text(bluetooth.stateText)
                    .font(.caption).foregroundStyle(.cyan)
                if bluetooth.devices.isEmpty {
                    Text("Aucun appareil détecté pour le moment.")
                        .font(.caption).foregroundStyle(.gray)
                } else {
                    ForEach(bluetooth.devices) { device in
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(.cyan)
                            VStack(alignment: .leading) {
                                Text(device.name).foregroundStyle(.white)
                                Text(device.id.uuidString)
                                    .font(.system(size: 9)).foregroundStyle(.gray)
                            }
                            Spacer()
                            Text("\(device.rssi) dBm")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Le scanner affiche les appareils Bluetooth LE détectables. Il ne permet pas de contrôler tous les appareils.")
                    .font(.caption2).foregroundStyle(.gray)
            }
            .padding()
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            card("Télécommande Samsung", "Ouvrir la télécommande",
                 "tv.fill") { selected = "TV" }
        }
    }

    private var tvScreen: some View {
        Group {
            section("SAMSUNG TV")
            VStack(spacing: 14) {
                Image(systemName: "tv.fill")
                    .font(.system(size: 52)).foregroundStyle(blue)
                Text("DOLPHY TV REMOTE").font(.title2.bold())
                Text("Téléviseur et iPhone sur le même réseau local.")
                    .font(.caption).foregroundStyle(.gray)
                    .multilineTextAlignment(.center)

                TextField("Adresse IP, ex. 192.168.1.25", text: $tv.ipAddress)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack {
                    Button("Connecter") { tv.connect() }
                        .buttonStyle(.borderedProminent)
                    Button("Déconnecter") { tv.disconnect() }
                        .buttonStyle(.bordered)
                }
                Text(tv.status)
                    .font(.caption).foregroundStyle(tv.isConnected ? .green : .cyan)
                    .multilineTextAlignment(.center)

                Divider().overlay(.white.opacity(0.2))
                Text("TÉLÉCOMMANDE").font(.caption.bold())
                    .tracking(2).foregroundStyle(.cyan)

                Button { tv.powerTV() } label: {
                    Label("POWER TV — ALLUMER / ÉTEINDRE", systemImage: "power")
                        .font(.headline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 17)
                        .background(Color.red.opacity(0.85))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                Text("Télécommande réseau Wi-Fi. L’iPhone ne possède pas d’émetteur infrarouge intégré ; un adaptateur IR compatible et son SDK seront nécessaires pour activer l’IR.")
                    .font(.caption2).foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                HStack {
                    remoteButton("KEY_VOLDOWN", "minus")
                    remoteButton("KEY_MUTE", "speaker.slash.fill")
                    remoteButton("KEY_VOLUP", "plus")
                }
                remoteButton("KEY_HOME", "house.fill", title: "Accueil TV")
                remoteButton("KEY_SOURCE", "rectangle.on.rectangle", title: "Source / HDMI")
                HStack {
                    remoteButton("KEY_MUTE", "speaker.slash.fill")
                    remoteButton("KEY_VOLUP", "speaker.wave.2.fill")
                    remoteButton("KEY_VOLDOWN", "speaker.wave.1.fill")
                }
                HStack {
                    remoteButton("KEY_CHUP", "chevron.up.2", title: "Chaîne +")
                    remoteButton("KEY_CHDOWN", "chevron.down.2", title: "Chaîne −")
                }
                HStack {
                    remoteButton("KEY_RED", "r.circle.fill", title: "Rouge")
                    remoteButton("KEY_GREEN", "g.circle.fill", title: "Vert")
                    remoteButton("KEY_YELLOW", "y.circle.fill", title: "Jaune")
                    remoteButton("KEY_BLUE", "b.circle.fill", title: "Bleu")
                }
                VStack(spacing: 8) {
                    remoteButton("KEY_UP", "chevron.up")
                    HStack {
                        remoteButton("KEY_LEFT", "chevron.left")
                        remoteButton("KEY_ENTER", "checkmark", title: "OK")
                        remoteButton("KEY_RIGHT", "chevron.right")
                    }
                    remoteButton("KEY_DOWN", "chevron.down")
                }
                remoteButton("KEY_RETURN", "arrow.uturn.backward", title: "Retour")
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }

    private var settingsScreen: some View {
        Group {
            section("PARAMÈTRES")
            VStack(alignment: .leading, spacing: 12) {
                Text("Dolphy V3.0").font(.headline)
                Text("Lampe torche : \(torchEnabled ? "activée" : "désactivée")")
                Text("Bluetooth : \(bluetooth.stateText)")
                Text("Télévision : \(tv.status)")
                Button("Afficher les informations") { showInfo = true }
                    .buttonStyle(.borderedProminent)
            }
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var bottomBar: some View {
        HStack {
            tab("Accueil", "house.fill")
            tab("Outils", "wrench.and.screwdriver.fill")
            tab("TV", "tv.fill")
            tab("Réglages", "gearshape.fill")
        }
        .padding(.vertical, 12)
        .background(.white.opacity(0.06))
    }

    private var infoScreen: some View {
        VStack(spacing: 18) {
            Image(systemName: "fish.fill")
                .font(.system(size: 56)).foregroundStyle(.cyan)
            Text("DOLPHY V3.0").font(.largeTitle.bold())
            Text("Pocket Tool iOS")
            Text("Application utilitaire indépendante.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Fermer") { showInfo = false }
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }

    private func section(_ title: String) -> some View {
        Text(title).font(.caption.bold()).tracking(2)
            .foregroundStyle(.cyan)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card(_ title: String, _ subtitle: String,
                      _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol).font(.title2)
                    .foregroundStyle(.cyan).frame(width: 35)
                VStack(alignment: .leading) {
                    Text(title).font(.headline).foregroundStyle(.white)
                    Text(subtitle).font(.caption).foregroundStyle(.gray)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.cyan)
            }
            .padding()
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func tab(_ name: String, _ symbol: String) -> some View {
        Button { selected = name } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                Text(name).font(.caption2)
            }
            .foregroundStyle(selected == name ? .cyan : .gray)
            .frame(maxWidth: .infinity)
        }
    }

    private func remoteButton(_ key: String, _ symbol: String,
                              title: String? = nil) -> some View {
        Button { tv.sendKey(key) } label: {
            HStack {
                Image(systemName: symbol)
                if let title { Text(title) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(13)
            .background(.white.opacity(0.09))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func toggleTorch() {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else {
            torchError = "Le flash n’est pas disponible sur cet appareil."
            return
        }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if torchEnabled {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            }
            torchEnabled.toggle()
            torchError = nil
        } catch {
            torchError = "Impossible de contrôler le flash : \(error.localizedDescription)"
        }
    }

    private func testHaptics() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }
}
