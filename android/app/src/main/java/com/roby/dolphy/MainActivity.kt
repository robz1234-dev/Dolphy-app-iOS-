package com.roby.dolphy

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.camera2.CameraManager
import android.hardware.ConsumerIrManager
import android.os.Build
import android.os.Bundle
import android.util.Base64
import android.view.HapticFeedbackConstants
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit

private val Night = Color(0xFF070B16)
private val Panel = Color(0xFF151D30)
private val Cyan = Color(0xFF42D9F5)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { DolphyApp() }
    }
}

private data class NearbyDevice(val address: String, val name: String, val rssi: Int)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DolphyApp() {
    val context = LocalContext.current
    val view = LocalView.current
    var page by remember { mutableStateOf("Accueil") }
    var torchOn by remember { mutableStateOf(false) }
    var torchError by remember { mutableStateOf("") }
    var scanning by remember { mutableStateOf(false) }
    var bluetoothStatus by remember { mutableStateOf("Bluetooth non démarré") }
    val devices = remember { mutableStateListOf<NearbyDevice>() }
    var ipAddress by remember { mutableStateOf("") }
    var tvStatus by remember { mutableStateOf("Non connecté") }
    var tvConnected by remember { mutableStateOf(false) }
    var socket by remember { mutableStateOf<WebSocket?>(null) }
    val client = remember { OkHttpClient.Builder().readTimeout(0, TimeUnit.MILLISECONDS).build() }
    var pendingAction by remember { mutableStateOf("") }
    val irManager = remember { context.getSystemService(Context.CONSUMER_IR_SERVICE) as? ConsumerIrManager }
    val irAvailable = remember { irManager?.hasIrEmitter() == true }
    var irStatus by remember { mutableStateOf(if (irAvailable) "Émetteur infrarouge détecté" else "Aucun émetteur IR intégré détecté") }

    fun requiredBluetoothPermissions(): Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }

    fun hasPermissions(permissions: Array<String>): Boolean =
        permissions.all { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

    @SuppressLint("MissingPermission")
    fun startScan() {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter = manager.adapter
        if (adapter == null || !adapter.isEnabled) {
            bluetoothStatus = "Bluetooth indisponible ou désactivé"
            return
        }
        val scanner = adapter.bluetoothLeScanner
        if (scanner == null) {
            bluetoothStatus = "Scanner Bluetooth LE indisponible"
            return
        }
        devices.clear()
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                val device = result.device
                val name = try { device.name } catch (_: SecurityException) { null } ?: result.scanRecord?.deviceName ?: "Appareil sans nom"
                val item = NearbyDevice(device.address, name, result.rssi)
                val old = devices.indexOfFirst { it.address == item.address }
                if (old >= 0) devices[old] = item else devices.add(item)
                devices.sortByDescending { it.rssi }
            }
            override fun onScanFailed(errorCode: Int) {
                scanning = false
                bluetoothStatus = "Échec du scan Bluetooth ($errorCode)"
            }
        }
        // Keep the callback on the composition so Stop can cancel it.
        currentScanCallback = callback
        try {
            scanner.startScan(callback)
            scanning = true
            bluetoothStatus = "Recherche des appareils Bluetooth LE…"
        } catch (_: SecurityException) {
            bluetoothStatus = "Autorisation Bluetooth refusée"
        } catch (e: Exception) {
            bluetoothStatus = "Erreur Bluetooth : ${e.localizedMessage}"
        }
    }

    fun stopScan() {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val callback = currentScanCallback
        try {
            if (callback != null) manager.adapter?.bluetoothLeScanner?.stopScan(callback)
        } catch (_: SecurityException) { }
        currentScanCallback = null
        scanning = false
        bluetoothStatus = "Recherche arrêtée"
    }

    fun toggleTorch() {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            pendingAction = "torch"
            return
        }
        try {
            val cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val cameraId = cameraManager.cameraIdList.firstOrNull {
                cameraManager.getCameraCharacteristics(it).get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            }
            if (cameraId == null) {
                torchError = "Flash non disponible sur cet appareil"
                return
            }
            cameraManager.setTorchMode(cameraId, !torchOn)
            torchOn = !torchOn
            torchError = ""
        } catch (e: Exception) {
            torchError = "Impossible de contrôler le flash : ${e.localizedMessage}"
        }
    }

    fun connectTv() {
        val host = ipAddress.trim()
        if (host.isBlank()) {
            tvStatus = "Saisis l’adresse IP de la télévision."
            return
        }
        socket?.close(1000, "Reconnect")
        val encodedName = Base64.encodeToString("Dolphy".toByteArray(), Base64.NO_WRAP)
        val url = "ws://$host:8001/api/v2/channels/samsung.remote.control?name=$encodedName"
        tvStatus = "Connexion en cours… Accepte la demande sur la TV si elle apparaît."
        val request = try { Request.Builder().url(url).build() } catch (_: Exception) {
            tvStatus = "Adresse IP invalide."
            return
        }
        socket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                tvConnected = true
                tvStatus = "TV connectée"
            }
            override fun onMessage(webSocket: WebSocket, text: String) {
                tvConnected = true
                tvStatus = "TV connectée"
            }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                tvConnected = false
                tvStatus = "Connexion interrompue : ${t.localizedMessage}"
            }
            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                tvConnected = false
                tvStatus = "Déconnecté"
            }
        })
    }

    fun sendTvKey(key: String) {
        val ws = socket
        if (ws == null || !tvConnected) {
            tvStatus = "Connecte d’abord la télévision."
            return
        }
        val message = JSONObject().apply {
            put("method", "ms.remote.control")
            put("params", JSONObject().apply {
                put("Cmd", "Click")
                put("DataOfCmd", key)
                put("Option", "false")
                put("TypeOfRemote", "SendRemoteKey")
            })
        }
        if (!ws.send(message.toString())) tvStatus = "Échec de l’envoi de la commande."
        else tvStatus = "Commande envoyée : $key"
    }

    // Samsung IR protocol: 38 kHz carrier, 32-bit address/command frame.
    // These standard codes are a starting profile; TV models may differ.
    fun sendSamsungIrKey(command: Int) {
        val manager = irManager
        if (manager == null || !irAvailable) {
            irStatus = "IR indisponible : branche un émetteur compatible ou utilise le Wi-Fi."
            return
        }
        try {
            val address = 0x07
            val frame = (address.toLong()) or
                ((address xor 0xFF).toLong() shl 8) or
                (command.toLong() shl 16) or
                ((command xor 0xFF).toLong() shl 24)
            val pattern = mutableListOf<Int>()
            pattern.add(4500); pattern.add(4500)
            for (bit in 0 until 32) {
                pattern.add(560)
                pattern.add(if (((frame shr bit) and 1L) == 1L) 1690 else 560)
            }
            pattern.add(560)
            manager.transmit(38000, pattern.toIntArray())
            irStatus = "Signal infrarouge envoyé (profil Samsung)."
        } catch (e: Exception) {
            irStatus = "Erreur IR : ${e.localizedMessage ?: "transmission impossible"}"
        }
    }

    fun powerTvOneButton() {
        var sent = false
        if (tvConnected) {
            sendTvKey("KEY_POWER")
            sent = true
        }
        if (irAvailable) {
            sendSamsungIrKey(0x02)
            sent = true
        }
        if (!sent) tvStatus = "Connecte la TV en Wi-Fi ou utilise un émetteur IR intégré."
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        val granted = results.values.all { it }
        when (pendingAction) {
            "torch" -> if (granted) toggleTorch() else torchError = "Autorisation caméra refusée"
            "scan" -> if (granted) startScan() else bluetoothStatus = "Autorisation Bluetooth refusée"
        }
        pendingAction = ""
    }

    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Cyan,
            background = Night,
            surface = Panel,
            onBackground = Color.White,
            onSurface = Color.White
        )
    ) {
        Scaffold(containerColor = Night, bottomBar = {
            NavigationBar(containerColor = Panel) {
                listOf("Accueil", "Outils", "TV", "Réglages").forEach { label ->
                    NavigationBarItem(
                        selected = page == label,
                        onClick = { page = label },
                        icon = { Text(when (label) { "Accueil" -> "⌂"; "Outils" -> "⚙"; "TV" -> "▣"; else -> "☰" }, fontSize = 20.sp) },
                        label = { Text(label) }
                    )
                }
            }
        }) { padding ->
            Column(
                modifier = Modifier.fillMaxSize().background(Night).padding(padding).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("🐬", fontSize = 34.sp)
                    Spacer(Modifier.width(10.dp))
                    Column {
                        Text("DOLPHY", fontSize = 25.sp, fontWeight = FontWeight.Bold, letterSpacing = 3.sp)
                        Text("POCKET TOOL V3.0", color = Color.LightGray, fontSize = 10.sp)
                    }
                }
                when (page) {
                    "Accueil" -> {
                        Text("TABLEAU DE BORD", color = Cyan, fontWeight = FontWeight.Bold)
                        ToolCard("Lampe torche", if (torchOn) "Activée" else "Désactivée") { toggleTorch() }
                        ToolCard("Vibration", "Tester le retour haptique") {
                            view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
                        }
                        ToolCard("Bluetooth", bluetoothStatus) {
                            page = "Outils"
                            if (hasPermissions(requiredBluetoothPermissions())) startScan()
                            else { pendingAction = "scan"; permissionLauncher.launch(requiredBluetoothPermissions()) }
                        }
                        ToolCard("Télécommande TV", "Télécommande Samsung") { page = "TV" }
                        ToolCard("Informations", "À propos de Dolphy") { page = "Réglages" }
                        if (torchError.isNotBlank()) Text(torchError, color = Color(0xFFFFB74D))
                    }
                    "Outils" -> {
                        Text("MES OUTILS", color = Cyan, fontWeight = FontWeight.Bold)
                        ToolCard("Lampe torche", if (torchOn) "Éteindre" else "Allumer") { toggleTorch() }
                        ToolCard("Test vibration", "Retour haptique") {
                            view.performHapticFeedback(HapticFeedbackConstants.CONFIRM)
                        }
                        Card(colors = CardDefaults.cardColors(containerColor = Panel)) {
                            Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("Scanner Bluetooth", fontWeight = FontWeight.Bold)
                                    Spacer(Modifier.weight(1f))
                                    Button(onClick = {
                                        if (scanning) stopScan()
                                        else if (hasPermissions(requiredBluetoothPermissions())) startScan()
                                        else { pendingAction = "scan"; permissionLauncher.launch(requiredBluetoothPermissions()) }
                                    }) { Text(if (scanning) "Arrêter" else "Scanner") }
                                }
                                Text(bluetoothStatus, color = Cyan, fontSize = 12.sp)
                                if (devices.isEmpty()) Text("Aucun appareil détecté pour le moment.", color = Color.LightGray, fontSize = 12.sp)
                                LazyColumn(modifier = Modifier.heightIn(max = 260.dp)) {
                                    items(devices, key = { it.address }) { device ->
                                        Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                                            Text(device.name, fontWeight = FontWeight.Medium)
                                            Text("${device.address} • ${device.rssi} dBm", color = Color.LightGray, fontSize = 10.sp)
                                        }
                                    }
                                }
                                Text("Le scanner détecte les appareils Bluetooth LE à proximité. Il ne permet pas de contrôler tous les appareils.", color = Color.LightGray, fontSize = 11.sp)
                            }
                        }
                        ToolCard("Télécommande Samsung", "Ouvrir la télécommande") { page = "TV" }
                    }
                    "TV" -> {
                        Text("SAMSUNG TV", color = Cyan, fontWeight = FontWeight.Bold)
                        Card(colors = CardDefaults.cardColors(containerColor = Panel)) {
                            Column(
                                Modifier.fillMaxWidth().padding(16.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Text("▣", color = Cyan, fontSize = 42.sp)
                                Text("DOLPHY TV REMOTE", fontWeight = FontWeight.Bold, fontSize = 19.sp)
                                Text("La TV et le téléphone doivent être sur le même réseau local.", color = Color.LightGray, fontSize = 12.sp)
                                OutlinedTextField(
                                    value = ipAddress,
                                    onValueChange = { ipAddress = it },
                                    label = { Text("Adresse IP de la TV") },
                                    placeholder = { Text("192.168.1.25") },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                    singleLine = true
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(onClick = { connectTv() }) { Text("Connecter") }
                                    OutlinedButton(onClick = {
                                        socket?.close(1000, "Déconnexion")
                                        socket = null
                                        tvConnected = false
                                        tvStatus = "Déconnecté"
                                    }) { Text("Déconnecter") }
                                }
                                Text(tvStatus, color = if (tvConnected) Color.Green else Cyan, fontSize = 12.sp)
                                HorizontalDivider(color = Color.DarkGray)
                                Text("TÉLÉCOMMANDE", color = Cyan, fontWeight = FontWeight.Bold)
                                Button(onClick = { powerTvOneButton() }, modifier = Modifier.fillMaxWidth()) {
                                    Text("⏻  POWER TV — IR + Wi-Fi", fontWeight = FontWeight.Bold)
                                }
                                Text("Infrarouge : $irStatus", color = Cyan, fontSize = 11.sp)
                                Text("Les commandes IR ci-dessous utilisent le profil Samsung de base ; certains modèles nécessitent des codes différents.", color = Color.LightGray, fontSize = 10.sp)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    TvKeyButton("−", "KEY_VOLDOWN", ::sendTvKey, Modifier.weight(1f))
                                    TvKeyButton("Muet", "KEY_MUTE", ::sendTvKey, Modifier.weight(1f))
                                    TvKeyButton("+", "KEY_VOLUP", ::sendTvKey, Modifier.weight(1f))
                                }
                                TvKeyButton("Accueil TV", "KEY_HOME", ::sendTvKey)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(onClick = { sendSamsungIrKey(0x0B) }, modifier = Modifier.weight(1f), enabled = irAvailable) { Text("IR Vol −") }
                                    Button(onClick = { sendSamsungIrKey(0x0F) }, modifier = Modifier.weight(1f), enabled = irAvailable) { Text("IR Muet") }
                                    Button(onClick = { sendSamsungIrKey(0x07) }, modifier = Modifier.weight(1f), enabled = irAvailable) { Text("IR Vol +") }
                                }
                                OutlinedButton(onClick = { sendSamsungIrKey(0x02) }, modifier = Modifier.fillMaxWidth(), enabled = irAvailable) {
                                    Text("Tester POWER infrarouge")
                                }
                                TvKeyButton("↑", "KEY_UP", ::sendTvKey)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    TvKeyButton("←", "KEY_LEFT", ::sendTvKey, Modifier.weight(1f))
                                    TvKeyButton("OK", "KEY_ENTER", ::sendTvKey, Modifier.weight(1f))
                                    TvKeyButton("→", "KEY_RIGHT", ::sendTvKey, Modifier.weight(1f))
                                }
                                TvKeyButton("↓", "KEY_DOWN", ::sendTvKey)
                                TvKeyButton("Retour", "KEY_RETURN", ::sendTvKey)
                            }
                        }
                    }
                    else -> {
                        Text("PARAMÈTRES", color = Cyan, fontWeight = FontWeight.Bold)
                        Card(colors = CardDefaults.cardColors(containerColor = Panel)) {
                            Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text("DOLPHY V3.0", fontWeight = FontWeight.Bold)
                                Text("Pocket Tool Android")
                                Text("Lampe torche : ${if (torchOn) "activée" else "désactivée"}")
                                Text("Bluetooth : $bluetoothStatus")
                                Text("Télévision : $tvStatus")
                                Text("Application utilitaire indépendante.", color = Color.LightGray, fontSize = 12.sp)
                            }
                        }
                    }
                }
            }
        }
    }
}

private var currentScanCallback: ScanCallback? = null

@Composable
private fun ToolCard(title: String, subtitle: String, onClick: () -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick),
        colors = CardDefaults.cardColors(containerColor = Panel),
        shape = RoundedCornerShape(16.dp)
    ) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("●", color = Cyan, fontSize = 20.sp)
            Spacer(Modifier.width(14.dp))
            Column {
                Text(title, fontWeight = FontWeight.SemiBold)
                Text(subtitle, color = Color.LightGray, fontSize = 12.sp)
            }
        }
    }
}

@Composable
private fun TvKeyButton(
    label: String,
    key: String,
    send: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    Button(onClick = { send(key) }, modifier = modifier.fillMaxWidth()) { Text(label) }
}
