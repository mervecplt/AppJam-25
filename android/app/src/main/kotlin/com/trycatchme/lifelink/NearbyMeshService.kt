package com.trycatchme.lifelink

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.*
import com.google.gson.Gson
import java.nio.charset.StandardCharsets
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

class NearbyMeshService : Service() {
    
    companion object {
        private const val TAG = "NearbyMeshService"
        private const val CHANNEL_ID = "mesh_network_channel"
        private const val NOTIFICATION_ID = 256
        private const val SERVICE_ID = "com.trycatchme.lifelink.mesh"
        
        // Strategy for mesh networking
        private val STRATEGY = Strategy.P2P_CLUSTER
        
        // Static reference to send events to Flutter
        var onAlertReceived: ((Map<String, Any>) -> Unit)? = null
        var onConnectionCountChanged: ((Int) -> Unit)? = null
        var onReachableCountChanged: ((Int) -> Unit)? = null  // Toplam erişilebilir cihaz sayısı
        var onChatMessageReceived: ((String, Map<String, Any>) -> Unit)? = null
        var onDiscoveryStatusChanged: ((String, String?) -> Unit)? = null  // status, deviceName
        
        private var instance: NearbyMeshService? = null
        
        fun getInstance(): NearbyMeshService? = instance
    }
    
    private var connectionsClient: ConnectionsClient? = null
    private var deviceId: String = ""
    private var userName: String = "Unknown"
    private var isAdvertising = false
    private var isDiscovering = false
    private var isAppInForeground = false
    
    fun setAppForegroundState(isForeground: Boolean) {
        isAppInForeground = isForeground
    }
    
    // Connected endpoints (direct connections)
    private val connectedEndpoints = ConcurrentHashMap<String, String>() // endpointId -> name
    private val pendingConnections = ConcurrentHashMap<String, String>()
    private val seenMessageIds = mutableSetOf<String>()
    
    // Mesh topology: deviceId -> set of neighbor deviceIds (for indirect connections)
    private val meshTopology = ConcurrentHashMap<String, MutableSet<String>>()
    
    private val gson = Gson()
    
    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        connectionsClient = Nearby.getConnectionsClient(this)
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        
        // Extract deviceId and userName from intent
        deviceId = intent?.getStringExtra("deviceId") ?: UUID.randomUUID().toString()
        userName = intent?.getStringExtra("userName") ?: "Unknown"
        
        // Start as foreground service
        val notification = createNotification()
        startForeground(NOTIFICATION_ID, notification)
        
        // Start mesh networking
        startMesh()
        
        return START_STICKY
    }
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    override fun onDestroy() {
        stopMesh()
        instance = null
        super.onDestroy()
    }
    
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Mesh Network Service",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Afet yardım ağı arka planda çalışıyor"
            }
            
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }
    
    private fun createNotification(): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("LifeLink Service")
            .setContentText("Mesh ağına bağlı: ${connectedEndpoints.size} cihaz")
            .setSmallIcon(R.drawable.ic_notification)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .build()
    }
    
    private fun updateNotification() {
        val notification = createNotification()
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(NOTIFICATION_ID, notification)
        
        // Notify Flutter about connection count change
        onConnectionCountChanged?.invoke(connectedEndpoints.size)
    }
    
    // --- Mesh Network Methods ---
    
    fun startMesh() {
        startAdvertising()
        startDiscovery()
    }
    
    fun stopMesh() {
        connectionsClient?.apply {
            stopAdvertising()
            stopDiscovery()
            stopAllEndpoints()
        }
        isAdvertising = false
        isDiscovering = false
        connectedEndpoints.clear()
    }
    
    private fun startAdvertising() {
        val advertisingOptions = AdvertisingOptions.Builder()
            .setStrategy(STRATEGY)
            .build()
        
        val name = "${userName}_$deviceId"
        
        connectionsClient?.startAdvertising(
            name,
            SERVICE_ID,
            connectionLifecycleCallback,
            advertisingOptions
        )?.addOnSuccessListener {
            isAdvertising = true
        }?.addOnFailureListener { e ->
            Log.e(TAG, "❌ Advertising failed: ${e.message}")
        }
    }
    
    private fun startDiscovery() {
        val discoveryOptions = DiscoveryOptions.Builder()
            .setStrategy(STRATEGY)
            .build()
        
        connectionsClient?.startDiscovery(
            SERVICE_ID,
            endpointDiscoveryCallback,
            discoveryOptions
        )?.addOnSuccessListener {
            isDiscovering = true
            onDiscoveryStatusChanged?.invoke("scanning", null)
        }?.addOnFailureListener { e ->
            Log.e(TAG, "❌ Discovery failed: ${e.message}")
            onDiscoveryStatusChanged?.invoke("error", e.message)
        }
    }
    
    // --- Callbacks ---
    
    // Retry için başarısız endpoint'leri takip et
    private val failedEndpoints = ConcurrentHashMap<String, Long>() // endpointId -> failTime
    private val RETRY_DELAY_MS = 3000L
    
    private val endpointDiscoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            
            val deviceName = info.endpointName.substringBefore("_")
            onDiscoveryStatusChanged?.invoke("found", deviceName)
            
            // Don't connect to self
            if (info.endpointName.contains(deviceId)) {
                return
            }
            
            // Already connected or connecting?
            if (connectedEndpoints.containsKey(endpointId) || pendingConnections.containsKey(endpointId)) {
                return
            }
            
            // Yakın zamanda başarısız olduysa bekle
            val lastFailTime = failedEndpoints[endpointId]
            if (lastFailTime != null && System.currentTimeMillis() - lastFailTime < RETRY_DELAY_MS) {
                return
            }
            
            // Deterministic connection: lower deviceId initiates
            val otherDeviceId = info.endpointName.substringAfterLast("_", "")
            if (deviceId < otherDeviceId) {
                onDiscoveryStatusChanged?.invoke("connecting", deviceName)
                pendingConnections[endpointId] = info.endpointName
                
                connectionsClient?.requestConnection(
                    "${userName}_$deviceId",
                    endpointId,
                    connectionLifecycleCallback
                )?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Request connection failed: ${e.message}")
                    pendingConnections.remove(endpointId)
                    failedEndpoints[endpointId] = System.currentTimeMillis()
                    onDiscoveryStatusChanged?.invoke("scanning", null)
                }
            }
        }
        
        override fun onEndpointLost(endpointId: String) {
            failedEndpoints.remove(endpointId) // Tekrar görünürse sıfırdan dene
            onDiscoveryStatusChanged?.invoke("scanning", null)
        }
    }
    
    private val connectionLifecycleCallback = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            
            // Auto-accept all connections
            connectionsClient?.acceptConnection(endpointId, payloadCallback)
            pendingConnections[endpointId] = info.endpointName
        }
        
        override fun onConnectionResult(endpointId: String, result: ConnectionResolution) {
            when (result.status.statusCode) {
                ConnectionsStatusCodes.STATUS_OK -> {
                    val name = pendingConnections.remove(endpointId) ?: "Unknown"
                    val deviceName = name.substringBefore("_")
                    connectedEndpoints[endpointId] = name
                    updateNotification()
                    
                    // Bağlantı başarılı
                    onDiscoveryStatusChanged?.invoke("connected", deviceName)
                    
                    // Bağlantı kurulunca DEVICE_INFO ve TOPOLOGY gönder
                    sendDeviceInfo(endpointId)
                    sendTopologyToAll()  // Tüm komşulara topoloji bilgisi gönder
                    
                    // Erişilebilir cihaz sayısını güncelle
                    val reachableCount = calculateReachableDevices()
                    onReachableCountChanged?.invoke(reachableCount)
                }
                ConnectionsStatusCodes.STATUS_CONNECTION_REJECTED -> {
                    pendingConnections.remove(endpointId)
                    onDiscoveryStatusChanged?.invoke("scanning", null)
                }
                else -> {
                    pendingConnections.remove(endpointId)
                    onDiscoveryStatusChanged?.invoke("scanning", null)
                }
            }
        }
        
        override fun onDisconnected(endpointId: String) {
            val deviceName = connectedEndpoints[endpointId] ?: "unknown"
            
            connectedEndpoints.remove(endpointId)
            failedEndpoints.remove(endpointId) // Yeniden bağlanabilmesi için temizle
            updateNotification()
            
            // Connection count değişikliğini bildir
            onConnectionCountChanged?.invoke(connectedEndpoints.size)
            
            // Flutter'a bildir
            onDiscoveryStatusChanged?.invoke("disconnected", deviceName.substringBefore("_"))
            
            // Otomatik yeniden bağlanma: 2 saniye sonra keşfi yeniden başlat
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                if (!isDiscovering) {
                    Log.d(TAG, "🔄 Auto-reconnect: Restarting discovery after disconnect")
                    startDiscovery()
                }
                if (!isAdvertising) {
                    Log.d(TAG, "🔄 Auto-reconnect: Restarting advertising after disconnect")
                    startAdvertising()
                }
            }, 2000)
        }
    }
    
    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            if (payload.type != Payload.Type.BYTES) return
            
            val bytes = payload.asBytes() ?: return
            val jsonStr = String(bytes, StandardCharsets.UTF_8)
            
            try {
                @Suppress("UNCHECKED_CAST")
                val data = gson.fromJson(jsonStr, Map::class.java) as Map<String, Any>
                handleMessage(endpointId, data)
            } catch (e: Exception) {
                Log.e(TAG, "❌ Failed to parse payload: ${e.message}")
            }
        }
        
        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {
            // Not needed for bytes
        }
    }
    
    // --- Message Handling ---
    
    private fun handleMessage(fromEndpoint: String, data: Map<String, Any>) {
        val msgType = data["type"] as? String ?: return
        val msgId = data["id"] as? String ?: "${System.currentTimeMillis()}_unknown"
        
        // Deduplication (only for ALERT type to prevent loops)
        if (msgType == "ALERT") {
            if (seenMessageIds.contains(msgId)) {
                return
            }
            seenMessageIds.add(msgId)
        }
        
        when (msgType) {
            "ALERT" -> {
                // No timestamp validation - phones may have different times
                
                // Forward to other peers
                broadcastMessage(data, excludeEndpoint = fromEndpoint)
                
                // Try to notify Flutter via callback
                val callbackExists = onAlertReceived != null
                
                var flutterHandled = false
                if (callbackExists && isAppInForeground) {
                    try {
                        onAlertReceived?.invoke(data)
                        flutterHandled = true
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ Error invoking Flutter callback", e)
                        flutterHandled = false
                    }
                }
                
                // Sadece Flutter handle edemediyse veya uygulama arka plandaysa native bildirimi göster
                // Bu çift bildirimi önler
                if (!flutterHandled) {
                    showAlertNotificationAndLaunchApp(data)
                }
            }
            "CHAT", "CHAT_ACK", "CHAT_SEEN", "DEVICE_INFO" -> {
                onChatMessageReceived?.invoke(fromEndpoint, data)
            }
            "TOPOLOGY" -> {
                // Komşu cihazın topoloji bilgisini al
                val senderDeviceId = data["deviceId"] as? String ?: return
                @Suppress("UNCHECKED_CAST")
                val neighbors = (data["neighbors"] as? List<String>) ?: emptyList()
                
                // Topolojiyi güncelle
                meshTopology[senderDeviceId] = neighbors.toMutableSet()
                
                // Toplam erişilebilir cihaz sayısını hesapla ve bildir
                val reachableCount = calculateReachableDevices()
                onReachableCountChanged?.invoke(reachableCount)
                
                Log.d(TAG, "📊 Topology updated from $senderDeviceId: ${neighbors.size} neighbors, total reachable: $reachableCount")
            }
            "HELP_RELAY" -> {
                
                // Forward to Flutter for processing (GatewayService will handle Firebase relay)
                onChatMessageReceived?.invoke(fromEndpoint, data)
                
                // Also forward to other peers (mesh propagation)
                broadcastMessage(data, excludeEndpoint = fromEndpoint)
            }
            else -> {
            }
        }
    }
    
    // Erişilebilir cihaz sayısını hesapla (BFS ile)
    private fun calculateReachableDevices(): Int {
        val reachable = mutableSetOf<String>()
        
        // Doğrudan bağlı cihazları ekle
        for ((_, name) in connectedEndpoints) {
            val neighborDeviceId = name.substringAfterLast("_", "")
            if (neighborDeviceId.isNotEmpty()) {
                reachable.add(neighborDeviceId)
            }
        }
        
        // Transitif bağlantıları ekle (2 hop)
        val queue = reachable.toMutableList()
        val visited = reachable.toMutableSet()
        
        while (queue.isNotEmpty()) {
            val current = queue.removeAt(0)
            val neighbors = meshTopology[current] ?: continue
            
            for (neighbor in neighbors) {
                if (neighbor != deviceId && neighbor !in visited) {
                    visited.add(neighbor)
                    reachable.add(neighbor)
                    // queue.add(neighbor) // Sadece 1 hop için yorum satırı, daha fazla hop için açın
                }
            }
        }
        
        return reachable.size
    }
    
    // --- Broadcast ---
    
    fun broadcastAlert(latitude: Double?, longitude: Double?) {
        val alertData = mutableMapOf<String, Any>(
            "id" to "${System.currentTimeMillis()}_$deviceId",
            "type" to "ALERT",
            "sender" to userName,
            "deviceId" to deviceId,
            "timestamp" to System.currentTimeMillis()
        )
        
        latitude?.let { alertData["latitude"] = it }
        longitude?.let { alertData["longitude"] = it }
        
        broadcastMessage(alertData)
    }
    
    private fun broadcastMessage(data: Map<String, Any>, excludeEndpoint: String? = null) {
        val jsonStr = gson.toJson(data)
        val payload = Payload.fromBytes(jsonStr.toByteArray(StandardCharsets.UTF_8))
        
        for (endpointId in connectedEndpoints.keys) {
            if (endpointId == excludeEndpoint) continue
            
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Failed to send to $endpointId: ${e.message}")
                }
        }
    }
    
    fun getConnectedCount(): Int = connectedEndpoints.size
    
    fun getConnectedDevices(): List<Map<String, String>> {
        return connectedEndpoints.map { (endpointId, name) ->
            val userName = name.substringBefore("_")
            mapOf(
                "endpointId" to endpointId,
                "userName" to userName,
                "fullName" to name
            )
        }
    }
    
    fun sendDirectMessage(endpointId: String, jsonPayload: String): Boolean {
        
        if (!connectedEndpoints.containsKey(endpointId)) {
            return false
        }
        
        val payload = Payload.fromBytes(jsonPayload.toByteArray(StandardCharsets.UTF_8))
        
        return try {
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnSuccessListener {
                }
                ?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Failed to send message to $endpointId: ${e.message}")
                }
            true
        } catch (e: Exception) {
            Log.e(TAG, "❌ Exception sending message: ${e.message}")
            false
        }
    }
    
    fun broadcastChatMessage(jsonPayload: String) {
        val payload = Payload.fromBytes(jsonPayload.toByteArray(StandardCharsets.UTF_8))
        
        for (endpointId in connectedEndpoints.keys) {
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Failed to broadcast to $endpointId: ${e.message}")
                }
        }
    }
    
    private fun sendDeviceInfo(toEndpointId: String) {
        val deviceInfo = mapOf(
            "type" to "DEVICE_INFO",
            "deviceName" to userName,
            "userId" to deviceId
        )
        val jsonStr = gson.toJson(deviceInfo)
        val payload = Payload.fromBytes(jsonStr.toByteArray(StandardCharsets.UTF_8))
        
        connectionsClient?.sendPayload(toEndpointId, payload)
            ?.addOnSuccessListener {
            }
            ?.addOnFailureListener { e ->
                Log.e(TAG, "❌ Failed to send DEVICE_INFO: ${e.message}")
            }
    }
    
    private fun sendTopologyToAll() {
        // Bu cihazın komşu listesini oluştur
        val neighbors = connectedEndpoints.values.mapNotNull { name ->
            name.substringAfterLast("_", "").takeIf { it.isNotEmpty() }
        }
        
        val topologyData = mapOf(
            "type" to "TOPOLOGY",
            "deviceId" to deviceId,
            "neighbors" to neighbors,
            "timestamp" to System.currentTimeMillis()
        )
        
        val jsonStr = gson.toJson(topologyData)
        val payload = Payload.fromBytes(jsonStr.toByteArray(StandardCharsets.UTF_8))
        
        for (endpointId in connectedEndpoints.keys) {
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Failed to send TOPOLOGY to $endpointId: ${e.message}")
                }
        }
        
        Log.d(TAG, "📊 Sent topology to ${connectedEndpoints.size} peers: $neighbors")
    }
    
    // Erişilebilir cihaz sayısını döndür (direkt + transitif)
    fun getReachableCount(): Int = calculateReachableDevices()
    
    private fun showAlertNotificationAndLaunchApp(data: Map<String, Any>) {
        // Create high-priority alert notification channel
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val alertChannel = NotificationChannel(
                "earthquake_alert",
                "Deprem Uyarıları",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Kritik deprem uyarıları"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 500, 500)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(alertChannel)
        }
        
        // Create full-screen intent to launch app
        val fullScreenIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or 
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or 
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("alert", true)
        }
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            1,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        val notification = NotificationCompat.Builder(this, "earthquake_alert")
            .setContentTitle("Afet uyarısı!")
            .setContentText("Bölgenizde afet uyarısı tespit edildi. Güvende kalın!")
            .setSmallIcon(R.drawable.ic_notification)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .setAutoCancel(true)
            .setVibrate(longArrayOf(0, 500, 500, 500, 500))
            .build()
        
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(999, notification)
        
        // Wake up the screen
        try {
            val powerManager = getSystemService(POWER_SERVICE) as android.os.PowerManager
            val wakeLock = powerManager.newWakeLock(
                android.os.PowerManager.FULL_WAKE_LOCK or 
                android.os.PowerManager.ACQUIRE_CAUSES_WAKEUP or
                android.os.PowerManager.ON_AFTER_RELEASE,
                "lifelink:alertWakeLock"
            )
            wakeLock.acquire(10000) // 10 seconds
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to acquire wake lock", e)
        }
        
        // Also launch the app directly
        try {
            startActivity(fullScreenIntent)
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to start activity from service", e)
        }
    }
}
