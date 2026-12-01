
import SwiftUI

struct DolphyView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "waveform")
                    .font(.system(size: 60))
                    .foregroundStyle(.blue)

                Text("Dolphy")
                    .font(.largeTitle.bold())

                Text("Bienvenue dans Dolphy !")
                    .font(.title3)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("Version 1.0")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("Accueil")
        }
    }
}

#Preview {
    DolphyView()
}
