# Dolphy Android

Portage Android de Dolphy V3.0, écrit en Kotlin avec Jetpack Compose.

## Fonctions incluses
- Lampe torche (si le téléphone possède un flash et après autorisation caméra).
- Test du retour haptique.
- Détection des appareils Bluetooth Low Energy à proximité.
- Télécommande Samsung Smart TV par WebSocket sur le réseau local.
- Écrans Accueil, Outils, TV et Réglages.

Le scanner BLE détecte les appareils compatibles, mais ne permet pas de contrôler arbitrairement tous les appareils Bluetooth. La télécommande dépend du modèle Samsung, de son micrologiciel et de l'autorisation donnée sur le téléviseur.

## Compiler
Ouvrir le dossier `android/` dans Android Studio, attendre la synchronisation Gradle, puis lancer la configuration `app` sur un appareil Android ou un émulateur.

La compilation CI est définie dans `.github/workflows/android.yml`.
