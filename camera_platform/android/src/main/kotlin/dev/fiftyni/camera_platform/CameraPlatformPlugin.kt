package dev.fiftyni.camera_platform

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * System-glue plugin for 50ni-image.
 *
 * Only Android platform capabilities live here (network binding, MulticastLock,
 * foreground service, MediaStore, permissions, USB MTP, key-value prefs for the
 * persistent initiator GUID). Protocol logic stays in the pure Dart
 * `packages/protocol` package.
 */
class CameraPlatformPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    ActivityAware, PluginRegistry.RequestPermissionsResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var networkEvents: EventChannel
    private lateinit var prefs: SharedPreferences
    private lateinit var appContext: Context

    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionNames: List<String> = emptyList()

    private var boundNetwork: Network? = null
    private var requestCallback: ConnectivityManager.NetworkCallback? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var watcherCallback: ConnectivityManager.NetworkCallback? = null
    private var eventSink: EventChannel.EventSink? = null

    // ConnectivityManager.NetworkCallback runs on ConnectivityThread, while
    // EventSink/MethodChannel.Result must be invoked on the main thread.
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun runOnMainThread(block: () -> Unit) {
        if (Looper.myLooper() == mainHandler.looper) block() else mainHandler.post(block)
    }

    private val connectivityManager: ConnectivityManager
        get() = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    private val wifiManager: WifiManager
        get() = appContext.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
        networkEvents = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME)
        networkEvents.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                eventSink = events
                startNetworkWatcher(events)
            }

            override fun onCancel(arguments: Any?) {
                stopNetworkWatcher()
                eventSink = null
            }
        })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "platformVersion" -> result.success("Android ${Build.VERSION.RELEASE}")
            "readGuid" -> result.success(prefs.getString(KEY_GUID, null))
            "writeGuid" -> {
                val hex = call.argument<String>("guid")
                if (hex == null || !GUID_HEX.matches(hex)) {
                    result.error(
                        "INVALID_GUID",
                        "GUID must be 32 hexadecimal characters",
                        null
                    )
                } else {
                    prefs.edit().putString(KEY_GUID, hex.lowercase()).apply()
                    result.success(true)
                }
            }
            "clearGuid" -> {
                prefs.edit().remove(KEY_GUID).apply()
                result.success(true)
            }
            "bindCurrentWifiNetwork" -> result.success(bindCurrentWifiNetwork())
            "requestCameraNetwork" -> {
                val ssid = call.argument<String>("ssid")
                if (ssid.isNullOrEmpty()) {
                    result.error("INVALID_SSID", "SSID must not be empty", null)
                } else {
                    val password = call.argument<String?>("password")
                    val timeoutMs = (call.argument<Int>("timeoutMs") ?: DEFAULT_TIMEOUT_MS)
                        .coerceIn(1_000, 60_000)
                    requestCameraNetwork(ssid, password, timeoutMs, result)
                }
            }
            "unbindProcessNetwork" -> result.success(unbindProcessNetwork())
            "acquireMulticastLock" -> result.success(acquireMulticastLock())
            "releaseMulticastLock" -> result.success(releaseMulticastLock())
            "hasNetworkPermissions" -> result.success(hasNetworkPermissions())
            // These may answer asynchronously from onRequestPermissionsResult;
            // only reply here when no permission dialog was needed.
            "requestNetworkPermissions" -> {
                if (requestNetworkPermissions(result)) result.success(true)
            }
            "hasWifiScanPermissions" -> result.success(hasWifiScanPermissions())
            "requestWifiScanPermissions" -> {
                if (requestWifiScanPermissions(result)) result.success(true)
            }
            "scanWifiNetworks" -> scanWifiNetworks(result)
            else -> result.notImplemented()
        }
    }

    /** Binds the process to the currently connected Wi-Fi link. */
    private fun bindCurrentWifiNetwork(): Boolean {
        val cm = connectivityManager
        val candidates = cm.allNetworks.mapNotNull { network ->
            cm.getNetworkCapabilities(network)?.let { caps -> network to caps }
        }.filter { (_, caps) -> caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) }
        // Prefer a Wi-Fi without internet (camera's direct AP), else any Wi-Fi.
        val chosen = candidates.firstOrNull { (_, caps) ->
            !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        }?.first ?: candidates.firstOrNull()?.first ?: return false
        return try {
            cm.bindProcessToNetwork(chosen)
            boundNetwork = chosen
            true
        } catch (_: SecurityException) {
            false
        }
    }

    /**
     * Asks Android to join the camera SSID and binds the process to it.
     * Uses [WifiNetworkSpecifier] so no location permission is needed on
     * Android 10+; the user sees a system dialog to approve the connection.
     */
    private fun requestCameraNetwork(
        ssid: String,
        password: String?,
        timeoutMs: Int,
        result: MethodChannel.Result,
    ) {
        releaseRequestCallback()
        val cm = connectivityManager
        val specifier = WifiNetworkSpecifier.Builder()
            .setSsid(ssid)
            .apply {
                if (!password.isNullOrEmpty()) setWpa2Passphrase(password)
            }
            .build()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifier)
            .build()
        var settled = false
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = runOnMainThread {
                if (settled) return@runOnMainThread
                settled = true
                boundNetwork = network
                try {
                    cm.bindProcessToNetwork(network)
                    result.success(true)
                } catch (_: SecurityException) {
                    result.success(false)
                }
            }

            override fun onUnavailable() = runOnMainThread {
                if (settled) return@runOnMainThread
                settled = true
                releaseRequestCallback()
                result.success(false)
            }

            override fun onLost(network: Network) = runOnMainThread {
                if (boundNetwork == network) {
                    boundNetwork = null
                    try {
                        cm.bindProcessToNetwork(null)
                    } catch (_: SecurityException) {
                        // Ignore.
                    }
                }
            }
        }
        requestCallback = callback
        try {
            cm.requestNetwork(request, callback, timeoutMs)
        } catch (e: SecurityException) {
            settled = true
            releaseRequestCallback()
            result.error("NETWORK_PERMISSION_DENIED", e.message, null)
        }
    }

    private fun unbindProcessNetwork(): Boolean {
        releaseRequestCallback()
        return try {
            connectivityManager.bindProcessToNetwork(null)
            boundNetwork = null
            true
        } catch (_: SecurityException) {
            false
        }
    }

    private fun acquireMulticastLock(): Boolean {
        val lock = multicastLock
        if (lock != null && lock.isHeld) return true
        return try {
            val created = wifiManager.createMulticastLock("50ni-image-ssdp").apply {
                setReferenceCounted(true)
                acquire()
            }
            multicastLock = created
            true
        } catch (_: SecurityException) {
            false
        } catch (_: UnsupportedOperationException) {
            false
        }
    }

    private fun releaseMulticastLock(): Boolean {
        val lock = multicastLock ?: return true
        return try {
            if (lock.isHeld) lock.release()
            multicastLock = null
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun releaseRequestCallback() {
        requestCallback?.let { runCatching { connectivityManager.unregisterNetworkCallback(it) } }
        requestCallback = null
    }

    private fun startNetworkWatcher(sink: EventChannel.EventSink) {
        stopNetworkWatcher()
        val cm = connectivityManager
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = runOnMainThread {
                if (eventSink !== sink) return@runOnMainThread
                val caps = cm.getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true) {
                    sink.success(mapOf("type" to "available"))
                }
            }

            override fun onLost(network: Network) = runOnMainThread {
                if (eventSink !== sink) return@runOnMainThread
                val caps = cm.getNetworkCapabilities(network)
                if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true) {
                    sink.success(mapOf("type" to "lost"))
                }
            }
        }
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .build()
        watcherCallback = callback
        try {
            cm.registerNetworkCallback(request, callback)
        } catch (_: SecurityException) {
            watcherCallback = null
        }
    }

    private fun stopNetworkWatcher() {
        watcherCallback?.let { runCatching { connectivityManager.unregisterNetworkCallback(it) } }
        watcherCallback = null
    }

    /** Permissions that are dangerous at runtime (others are install-time). */
    private fun runtimePermissions(): List<String> {
        val permissions = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 33) {
            permissions.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        return permissions
    }

    /**
     * Permissions needed to read Wi-Fi scan results (camera hotspot discovery).
     * Android 10+ also requires location services to be switched on; that is
     * checked separately in [scanWifiNetworks].
     */
    private fun scanRuntimePermissions(): List<String> {
        val permissions = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION)
        if (Build.VERSION.SDK_INT >= 33) {
            permissions.add(Manifest.permission.NEARBY_WIFI_DEVICES)
        }
        return permissions
    }

    private fun hasWifiScanPermissions(): Boolean =
        scanRuntimePermissions().all { isGranted(it) }

    private fun isLocationEnabled(): Boolean {
        return try {
            val lm = appContext.getSystemService(Context.LOCATION_SERVICE) as LocationManager
            if (Build.VERSION.SDK_INT >= 28) {
                lm.isLocationEnabled
            } else {
                Settings.Secure.getInt(
                    appContext.contentResolver,
                    Settings.Secure.LOCATION_MODE,
                    Settings.Secure.LOCATION_MODE_OFF
                ) != Settings.Secure.LOCATION_MODE_OFF
            }
        } catch (_: Exception) {
            true
        }
    }

    /**
     * Scans visible Wi-Fi networks and returns `{networks: [{ssid, rssi}], error?}`
     * sorted by signal strength. Never throws to Dart for expected conditions
     * (permission denied, location disabled, Wi-Fi off); those are reported as
     * an `error` code so the UI can show a readable hint.
     */
    private fun scanWifiNetworks(result: MethodChannel.Result) {
        val wifi = wifiManager
        if (!wifi.isWifiEnabled) {
            result.success(scanOutcome(emptyList(), "wifi_disabled"))
            return
        }
        if (!isGranted(Manifest.permission.ACCESS_FINE_LOCATION)) {
            result.success(scanOutcome(emptyList(), "permission_denied"))
            return
        }
        if (!isLocationEnabled()) {
            result.success(scanOutcome(emptyList(), "location_disabled"))
            return
        }
        try {
            wifi.startScan()
        } catch (_: SecurityException) {
            result.success(scanOutcome(emptyList(), "permission_denied"))
            return
        } catch (_: Exception) {
            // Scan throttling or vendor restrictions: fall back to cached results.
        }
        val immediate = collectScanResults()
        if (immediate.isNotEmpty()) {
            result.success(scanOutcome(immediate, null))
            return
        }
        // First scan often delivers results asynchronously; read again shortly.
        mainHandler.postDelayed(
            { result.success(scanOutcome(collectScanResults(), null)) },
            SCAN_WAIT_MS
        )
    }

    private fun collectScanResults(): List<Map<String, Any>> {
        val best = LinkedHashMap<String, Map<String, Any>>()
        try {
            for (entry in wifiManager.scanResults) {
                val ssid = entry.SSID?.trim().orEmpty()
                if (ssid.isEmpty() || ssid == "<unknown ssid>") continue
                val previous = best[ssid]
                if (previous == null || (previous["rssi"] as Int) < entry.level) {
                    best[ssid] = mapOf("ssid" to ssid, "rssi" to entry.level)
                }
            }
        } catch (_: SecurityException) {
            // Treated as empty; caller reports location/permission state.
        }
        return best.values.sortedByDescending { it["rssi"] as Int }
    }

    private fun scanOutcome(networks: List<Map<String, Any>>, error: String?): Map<String, Any> {
        val out = mutableMapOf<String, Any>("networks" to networks)
        if (error != null) out["error"] = error
        return out
    }

    private fun isGranted(permission: String): Boolean =
        appContext.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Returns true when all runtime permissions needed for camera Wi-Fi are granted. */
    private fun hasNetworkPermissions(): Boolean =
        runtimePermissions().all { isGranted(it) }

    /**
     * Requests missing runtime permissions. Returns `true` immediately if
     * already granted or if no Activity is attached; otherwise the result is
     * delivered asynchronously via [onRequestPermissionsResult].
     */
    private fun requestNetworkPermissions(result: MethodChannel.Result): Boolean =
        requestRuntimePermissions(runtimePermissions(), result)

    private fun requestWifiScanPermissions(result: MethodChannel.Result): Boolean =
        requestRuntimePermissions(scanRuntimePermissions(), result)

    private fun requestRuntimePermissions(
        permissions: List<String>,
        result: MethodChannel.Result,
    ): Boolean {
        val missing = permissions.filterNot { isGranted(it) }
        if (missing.isEmpty()) return true
        val currentActivity = activity
        if (currentActivity == null) {
            result.error("NO_ACTIVITY", "Activity is not attached", null)
            return false
        }
        // Only one permission request can be in flight at a time.
        pendingPermissionResult?.error("PERMISSION_REQUEST_IN_FLIGHT", "Another request is pending", null)
        pendingPermissionResult = result
        pendingPermissionNames = missing
        currentActivity.requestPermissions(missing.toTypedArray(), REQUEST_CODE_PERMISSIONS)
        return false
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_PERMISSIONS) return false
        val result = pendingPermissionResult ?: return true
        pendingPermissionResult = null
        val allGranted = pendingPermissionNames.all { name ->
            val index = permissions.indexOf(name)
            index >= 0 && index < grantResults.size &&
                grantResults[index] == PackageManager.PERMISSION_GRANTED
        }
        result.success(allGranted)
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        clearActivity()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        clearActivity()
    }

    private fun clearActivity() {
        pendingPermissionResult?.error("ACTIVITY_DETACHED", "Activity detached during permission request", null)
        pendingPermissionResult = null
        pendingPermissionNames = emptyList()
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        releaseRequestCallback()
        stopNetworkWatcher()
        releaseMulticastLock()
        clearActivity()
        boundNetwork?.let { runCatching { connectivityManager.bindProcessToNetwork(null) } }
        boundNetwork = null
        channel.setMethodCallHandler(null)
        networkEvents.setStreamHandler(null)
    }

    companion object {
        private const val CHANNEL_NAME = "dev.fiftyni.image/camera_platform"
        private const val EVENT_CHANNEL_NAME = "dev.fiftyni.image/camera_network_events"
        private const val PREFS_NAME = "fifty_ni_image"
        private const val KEY_GUID = "initiator_guid"
        private const val DEFAULT_TIMEOUT_MS = 20_000
        private const val SCAN_WAIT_MS = 1_500L
        private const val REQUEST_CODE_PERMISSIONS = 0x4E49
        private val GUID_HEX = Regex("^[0-9a-fA-F]{32}$")
    }
}
