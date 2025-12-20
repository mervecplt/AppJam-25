package com.example.banuappjam2025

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
        private const val SERVICE_ID = "com.example.banuappjam2025.mesh"
        
        // Strategy for mesh networking
        private val STRATEGY = Strategy.P2P_CLUSTER
        
        // Static reference to send events to Flutter
        var onAlertReceived: ((Map<String, Any>) -> Unit)? = null
        var onConnectionCountChanged: ((Int) -> Unit)? = null
        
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
        Log.d(TAG, "📱 App foreground state: $isForeground")
    }
    
    // Connected endpoints
    private val connectedEndpoints = ConcurrentHashMap<String, String>() // endpointId -> name
    private val pendingConnections = ConcurrentHashMap<String, String>()
    private val seenMessageIds = mutableSetOf<String>()
    
    private val gson = Gson()
    
    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        connectionsClient = Nearby.getConnectionsClient(this)
        Log.d(TAG, "🚀 NearbyMeshService onCreate")
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "🚀 NearbyMeshService onStartCommand")
        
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
        Log.d(TAG, "🛑 NearbyMeshService onDestroy")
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
            .setContentTitle("AfetYardım Aktif")
            .setContentText("Mesh ağına bağlı: ${connectedEndpoints.size} cihaz")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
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
        Log.d(TAG, "🌐 Starting Mesh Network")
        startAdvertising()
        startDiscovery()
    }
    
    fun stopMesh() {
        Log.d(TAG, "🛑 Stopping Mesh Network")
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
            Log.d(TAG, "✅ Advertising started: $name")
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
            Log.d(TAG, "✅ Discovery started")
            isDiscovering = true
        }?.addOnFailureListener { e ->
            Log.e(TAG, "❌ Discovery failed: ${e.message}")
        }
    }
    
    // --- Callbacks ---
    
    private val endpointDiscoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            Log.d(TAG, "📡 Endpoint found: $endpointId (${info.endpointName})")
            
            // Don't connect to self
            if (info.endpointName.contains(deviceId)) {
                Log.d(TAG, "⏭️ Skipping self connection")
                return
            }
            
            // Already connected or connecting?
            if (connectedEndpoints.containsKey(endpointId) || pendingConnections.containsKey(endpointId)) {
                return
            }
            
            // Deterministic connection: lower deviceId initiates
            val otherDeviceId = info.endpointName.substringAfterLast("_", "")
            if (deviceId < otherDeviceId) {
                Log.d(TAG, "🔌 Requesting connection to $endpointId")
                pendingConnections[endpointId] = info.endpointName
                
                connectionsClient?.requestConnection(
                    "${userName}_$deviceId",
                    endpointId,
                    connectionLifecycleCallback
                )?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Request connection failed: ${e.message}")
                    pendingConnections.remove(endpointId)
                }
            }
        }
        
        override fun onEndpointLost(endpointId: String) {
            Log.d(TAG, "📴 Endpoint lost: $endpointId")
        }
    }
    
    private val connectionLifecycleCallback = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            Log.d(TAG, "🤝 Connection initiated: $endpointId (${info.endpointName})")
            
            // Auto-accept all connections
            connectionsClient?.acceptConnection(endpointId, payloadCallback)
            pendingConnections[endpointId] = info.endpointName
        }
        
        override fun onConnectionResult(endpointId: String, result: ConnectionResolution) {
            when (result.status.statusCode) {
                ConnectionsStatusCodes.STATUS_OK -> {
                    Log.d(TAG, "✅ Connected to $endpointId")
                    val name = pendingConnections.remove(endpointId) ?: "Unknown"
                    connectedEndpoints[endpointId] = name
                    updateNotification()
                }
                ConnectionsStatusCodes.STATUS_CONNECTION_REJECTED -> {
                    Log.d(TAG, "❌ Connection rejected: $endpointId")
                    pendingConnections.remove(endpointId)
                }
                else -> {
                    Log.d(TAG, "❌ Connection failed: $endpointId (${result.status})")
                    pendingConnections.remove(endpointId)
                }
            }
        }
        
        override fun onDisconnected(endpointId: String) {
            Log.d(TAG, "📴 Disconnected: $endpointId")
            connectedEndpoints.remove(endpointId)
            updateNotification()
        }
    }
    
    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            if (payload.type != Payload.Type.BYTES) return
            
            val bytes = payload.asBytes() ?: return
            val jsonStr = String(bytes, StandardCharsets.UTF_8)
            Log.d(TAG, "📦 Payload received: $jsonStr")
            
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
        val msgId = data["id"] as? String ?: return
        val msgType = data["type"] as? String ?: return
        
        // Deduplication
        if (seenMessageIds.contains(msgId)) {
            Log.d(TAG, "♻️ Duplicate message: $msgId")
            return
        }
        seenMessageIds.add(msgId)
        
        Log.d(TAG, "📨 Processing message: $msgType")
        
        when (msgType) {
            "ALERT" -> {
                // No timestamp validation - phones may have different times
                
                Log.d(TAG, "🚨 ALERT RECEIVED!")
                
                // Forward to other peers
                broadcastMessage(data, excludeEndpoint = fromEndpoint)
                
                // Try to notify Flutter via callback
                val callbackExists = onAlertReceived != null
                Log.d(TAG, "📱 Flutter callback exists: $callbackExists, App foreground: $isAppInForeground")
                
                if (callbackExists) {
                    try {
                        onAlertReceived?.invoke(data)
                        Log.d(TAG, "✅ Flutter callback invoked successfully")
                    } catch (e: Exception) {
                        Log.e(TAG, "❌ Error invoking Flutter callback", e)
                    }
                }
                
                // ALWAYS show notification and launch app for alerts
                // This ensures user sees alert even if Flutter callback fails
                Log.d(TAG, "🚀 Launching app with alert...")
                showAlertNotificationAndLaunchApp(data)
            }
            else -> {
                Log.d(TAG, "Unknown message type: $msgType")
            }
        }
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
        
        Log.d(TAG, "🚨 Broadcasting alert to ${connectedEndpoints.size} peers")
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
            Log.e(TAG, "❌ Cannot send to unknown endpoint: $endpointId")
            return false
        }
        
        val payload = Payload.fromBytes(jsonPayload.toByteArray(StandardCharsets.UTF_8))
        
        return try {
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnSuccessListener {
                    Log.d(TAG, "✅ Message sent to $endpointId")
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
        Log.d(TAG, "📢 Broadcasting chat message to ${connectedEndpoints.size} peers")
        val payload = Payload.fromBytes(jsonPayload.toByteArray(StandardCharsets.UTF_8))
        
        for (endpointId in connectedEndpoints.keys) {
            connectionsClient?.sendPayload(endpointId, payload)
                ?.addOnFailureListener { e ->
                    Log.e(TAG, "❌ Failed to broadcast to $endpointId: ${e.message}")
                }
        }
    }
    
    private fun showAlertNotificationAndLaunchApp(data: Map<String, Any>) {
        val sender = data["sender"] as? String ?: "Unknown"
        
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
            .setContentTitle("🚨 DEPREM UYARISI!")
            .setContentText("$sender tarafından uyarı gönderildi!")
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .setAutoCancel(true)
            .setVibrate(longArrayOf(0, 500, 500, 500, 500))
            .build()
        
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(999, notification)
        
        Log.d(TAG, "📢 Alert notification shown, launching app...")
        
        // Wake up the screen
        try {
            val powerManager = getSystemService(POWER_SERVICE) as android.os.PowerManager
            val wakeLock = powerManager.newWakeLock(
                android.os.PowerManager.FULL_WAKE_LOCK or 
                android.os.PowerManager.ACQUIRE_CAUSES_WAKEUP or
                android.os.PowerManager.ON_AFTER_RELEASE,
                "banuappjam2025:alertWakeLock"
            )
            wakeLock.acquire(10000) // 10 seconds
            Log.d(TAG, "📱 Screen wake lock acquired")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to acquire wake lock", e)
        }
        
        // Also launch the app directly
        try {
            startActivity(fullScreenIntent)
            Log.d(TAG, "✅ Activity started successfully")
        } catch (e: Exception) {
            Log.e(TAG, "❌ Failed to start activity from service", e)
        }
    }
}
