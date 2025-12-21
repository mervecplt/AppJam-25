package com.trycatchme.lifelink

import android.content.Intent
import android.os.Build
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    
    companion object {
        private const val TAG = "MainActivity"
        private const val METHOD_CHANNEL = "com.trycatchme.lifelink/mesh"
        private const val ALERT_METHOD_CHANNEL = "com.trycatchme.lifelink/alert"
        private const val ALERT_EVENT_CHANNEL = "com.trycatchme.lifelink/alerts"
        private const val CONNECTION_EVENT_CHANNEL = "com.trycatchme.lifelink/connections"
        private const val CHAT_EVENT_CHANNEL = "com.trycatchme.lifelink/chat"
        private const val DISCOVERY_EVENT_CHANNEL = "com.trycatchme.lifelink/discovery"
    }
    
    private var alertEventSink: EventChannel.EventSink? = null
    private var connectionEventSink: EventChannel.EventSink? = null
    private var chatEventSink: EventChannel.EventSink? = null
    private var discoveryEventSink: EventChannel.EventSink? = null
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Alert Method Channel - for bringing app to front and volume control
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALERT_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "bringToFront" -> {
                        bringAppToFront()
                        result.success(true)
                    }
                    "setSystemVolume" -> {
                        val volumePercent = call.argument<Double>("volume") ?: 1.0
                        setSystemVolume(volumePercent)
                        result.success(true)
                    }
                    "getMaxVolume" -> {
                        val audioManager = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
                        val maxVolume = audioManager.getStreamMaxVolume(android.media.AudioManager.STREAM_MUSIC)
                        result.success(maxVolume)
                    }
                    else -> result.notImplemented()
                }
            }
        
        // Method Channel for commands
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startMesh" -> {
                        val deviceId = call.argument<String>("deviceId") ?: ""
                        val userName = call.argument<String>("userName") ?: "Unknown"
                        startMeshService(deviceId, userName)
                        result.success(true)
                    }
                    "stopMesh" -> {
                        stopMeshService()
                        result.success(true)
                    }
                    "broadcastAlert" -> {
                        val latitude = call.argument<Double>("latitude")
                        val longitude = call.argument<Double>("longitude")
                        NearbyMeshService.getInstance()?.broadcastAlert(latitude, longitude)
                        result.success(true)
                    }
                    "getConnectedCount" -> {
                        val count = NearbyMeshService.getInstance()?.getConnectedCount() ?: 0
                        result.success(count)
                    }
                    "getConnectedDevices" -> {
                        val devices = NearbyMeshService.getInstance()?.getConnectedDevices() ?: emptyList()
                        result.success(devices)
                    }
                    "getReachableCount" -> {
                        val count = NearbyMeshService.getInstance()?.getReachableCount() ?: 0
                        result.success(count)
                    }
                    "sendDirectMessage" -> {
                        val endpointId = call.argument<String>("endpointId") ?: ""
                        val payload = call.argument<String>("payload") ?: ""
                        val success = NearbyMeshService.getInstance()?.sendDirectMessage(endpointId, payload) ?: false
                        result.success(success)
                    }
                    "broadcastMessage" -> {
                        val payload = call.argument<String>("payload") ?: ""
                        NearbyMeshService.getInstance()?.broadcastChatMessage(payload)
                        result.success(true)
                    }
                    "checkLaunchIntent" -> {
                        // Check if app was launched from alert notification
                        // Check if app was launched from alert notification
                        val isFromAlert = intent?.getBooleanExtra("alert", false) ?: false
                        // Clear the flag after checking
                        intent?.removeExtra("alert")
                        result.success(isFromAlert)
                    }
                    else -> result.notImplemented()
                }
            }
        
        // Event Channel for alerts
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ALERT_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    alertEventSink = events
                    NearbyMeshService.onAlertReceived = { alertData ->
                        runOnUiThread {
                            alertEventSink?.success(alertData)
                        }
                    }
                }
                
                override fun onCancel(arguments: Any?) {
                    alertEventSink = null
                    NearbyMeshService.onAlertReceived = null
                }
            })
        
        // Event Channel for connection count changes
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CONNECTION_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    connectionEventSink = events
                    NearbyMeshService.onConnectionCountChanged = { count ->
                        runOnUiThread {
                            connectionEventSink?.success(count)
                        }
                    }
                }
                
                override fun onCancel(arguments: Any?) {
                    connectionEventSink = null
                    NearbyMeshService.onConnectionCountChanged = null
                }
            })
        
        // Event Channel for chat messages
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CHAT_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    chatEventSink = events
                    NearbyMeshService.onChatMessageReceived = { fromEndpoint, data ->
                        runOnUiThread {
                            val chatData = data.toMutableMap()
                            chatData["fromEndpoint"] = fromEndpoint
                            chatEventSink?.success(chatData)
                        }
                    }
                }
                
                override fun onCancel(arguments: Any?) {
                    chatEventSink = null
                    NearbyMeshService.onChatMessageReceived = null
                }
            })
        
        // Event Channel for discovery status
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, DISCOVERY_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    discoveryEventSink = events
                    NearbyMeshService.onDiscoveryStatusChanged = { status, deviceName ->
                        runOnUiThread {
                            discoveryEventSink?.success(mapOf(
                                "status" to status,
                                "deviceName" to deviceName
                            ))
                        }
                    }
                }
                
                override fun onCancel(arguments: Any?) {
                    discoveryEventSink = null
                    NearbyMeshService.onDiscoveryStatusChanged = null
                }
            })
    }
    
    private fun startMeshService(deviceId: String, userName: String) {
        val intent = Intent(this, NearbyMeshService::class.java).apply {
            putExtra("deviceId", deviceId)
            putExtra("userName", userName)
        }
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }
    
    private fun bringAppToFront() {
        try {
            // Ekranı aç
            val powerManager = getSystemService(POWER_SERVICE) as android.os.PowerManager
            if (!powerManager.isInteractive) {
                val wakeLock = powerManager.newWakeLock(
                    android.os.PowerManager.FULL_WAKE_LOCK or
                    android.os.PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    android.os.PowerManager.ON_AFTER_RELEASE,
                    "LifeLink:AlertWakeLock"
                )
                wakeLock.acquire(3000L)
            }
            
            // Uygulamayı öne getir
            val intent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or 
                        Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("fromAlert", true)
            }
            startActivity(intent)
            
            // ActivityManager ile de dene
            val activityManager = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
            activityManager.moveTaskToFront(taskId, android.app.ActivityManager.MOVE_TASK_WITH_HOME)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to bring app to front: ${e.message}")
        }
    }
    
    private fun setSystemVolume(volumePercent: Double) {
        try {
            val audioManager = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
            val maxVolume = audioManager.getStreamMaxVolume(android.media.AudioManager.STREAM_MUSIC)
            val targetVolume = (maxVolume * volumePercent).toInt().coerceIn(0, maxVolume)
            audioManager.setStreamVolume(
                android.media.AudioManager.STREAM_MUSIC,
                targetVolume,
                0 // No flags (silent)
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to set system volume: ${e.message}")
        }
    }
    
    private fun stopMeshService() {
        stopService(Intent(this, NearbyMeshService::class.java))
    }
    
    override fun onResume() {
        super.onResume()
        NearbyMeshService.getInstance()?.setAppForegroundState(true)
    }
    
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent) // Update the activity's intent
        
        val isFromAlert = intent.getBooleanExtra("alert", false)
        
        if (isFromAlert) {
            // Send alert trigger to Flutter via EventChannel
            alertEventSink?.success(mapOf(
                "type" to "ALERT",
                "sender" to "Mesh Network",
                "fromIntent" to true
            ))
        }
    }
    
    override fun onPause() {
        super.onPause()
        NearbyMeshService.getInstance()?.setAppForegroundState(false)
    }
}
