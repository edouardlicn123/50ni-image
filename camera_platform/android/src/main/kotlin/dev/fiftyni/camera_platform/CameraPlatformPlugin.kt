package dev.fiftyni.camera_platform

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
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
    private var silentRequest: SilentWifiRequest? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var wifiLock: WifiManager.WifiLock? = null
    private var sentinelRunnable: Runnable? = null
    private var watcherCallback: ConnectivityManager.NetworkCallback? = null
    private var eventSink: EventChannel.EventSink? = null

    // Kept so a network torn down by the framework can be re-requested with
    // the exact same (already user-approved) specifier.
    private var cameraSsid: String? = null
    private var cameraPassword: String? = null
    private var reacquireRunnable: Runnable? = null
    private var reacquireAttempts = 0

    // A join attempt that has not settled yet. Only one may be in flight:
    // every extra `requestNetwork` re-shows the system confirmation sheet.
    private var joinInFlight = false

    // Consecutive failed joins per SSID, reported to Dart as `attempts`.
    private val joinFailureCounts = mutableMapOf<String, Int>()

    // Set when the supplicant reports an authentication failure while a join
    // is pending; cleared when the next attempt starts.
    private var authErrorSeen = false
    private var pendingJoinSsid: String? = null
    private var authReceiver: BroadcastReceiver? = null

    // Guards against repeating the "re-acquire gave up" notification.
    private var reacquireExhausted = false

    // Route-3 recovery ladder. A saved-network reuse is tried once per
    // recovery cycle, and the system Wi-Fi settings screen is offered at most
    // once per join session. `suggestionStatus` is reported back in `detail`
    // because Honor/EMUI drops third-party Log.d.
    private var savedNetworkReuseTried = false
    private var registrationOffered = false
    private var suggestionStatus = -1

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
        registerAuthErrorReceiver()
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
            "readWifiPassword" -> {
                val ssid = call.argument<String>("ssid")
                result.success(readWifiPassword(ssid))
            }
            "saveWifiPassword" -> {
                val ssid = call.argument<String>("ssid")
                val password = call.argument<String>("password")
                if (ssid.isNullOrEmpty()) {
                    result.error("INVALID_SSID", "SSID must not be empty", null)
                } else {
                    prefs.edit().putString(passwordKey(ssid), password.orEmpty()).apply()
                    result.success(true)
                }
            }
            "clearWifiPassword" -> {
                val ssid = call.argument<String>("ssid")
                val includeLegacy = call.argument<Boolean>("includeLegacy") ?: false
                result.success(clearWifiPassword(ssid, includeLegacy))
            }
            "getCurrentWifiSsid" -> result.success(currentWifiSsid())
            "listRememberedSsids" -> result.success(rememberedSsids())
            "cameraBssid" -> result.success(prefs.getString(KEY_CAMERA_BSSID, null))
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
            "openWifiAddNetworks" -> {
                val ssid = call.argument<String>("ssid")
                if (ssid.isNullOrEmpty()) {
                    result.error("INVALID_SSID", "SSID must not be empty", null)
                } else {
                    result.success(
                        openWifiAddNetworks(ssid, call.argument<String?>("password"))
                    )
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
     * Asks Android to join the camera SSID via [WifiNetworkSpecifier].
     *
     * This is the only third-party API that actually *forces* Android to leave
     * an internet-capable Wi-Fi for a no-internet camera hotspot. A
     * [WifiNetworkSuggestion] is merely a candidate; on this Honor Android 12
     * device `dumpsys wifi` showed `ConnectAttempt: 0` for the camera SSID
     * while the phone stayed on the home Wi-Fi. The cost is the system's
     * one-time per-request "connect to this network?" sheet, which the user
     * explicitly accepted after the silent path failed twice.
     *
     * Mirrors SonyCompanion `requestWifiDirectNetwork` (`addTransportType(WIFI)`
     * + `removeCapability(INTERNET)` + the no-timeout `requestNetwork`
     * overload) and a7c-lut-studio's `releaseCameraWifi` note: the callback
     * must stay registered while the camera network is in use, because
     * unregistering releases the request and Android tears the network down.
     *
     * Order:
     * 1. Already connected to [ssid] -> bind immediately (no dialog).
     * 2. Try the system's saved config via `enableNetwork` (silent, no dialog).
     * 3. Otherwise request the exact SSID via [WifiNetworkSpecifier] and bind
     *    the process on `onAvailable`; `onUnavailable` reports whether the
     *    hotspot was visible so Dart can distinguish a missing hotspot from a
     *    rejected/cancelled request.
     */
    private fun requestCameraNetwork(
        ssid: String,
        password: String?,
        timeoutMs: Int,
        result: MethodChannel.Result,
    ) {
        val alreadyOnTarget = currentWifiSsid() == ssid
        if (alreadyOnTarget && bindCurrentWifiNetwork()) {
            Log.d(TAG, "camera wifi: already connected to $ssid")
            result.success(joinOutcome(true, "connected"))
            return
        }
        // Releasing the previous request tears the camera AP down (the request
        // is what holds the no-internet hotspot up), so only drop it when we
        // are not currently sitting on that AP.
        if (!alreadyOnTarget) releaseSilentRequest()
        val savedEnabled = tryEnableSavedNetwork(ssid)
        requestViaSpecifier(ssid, password, timeoutMs, savedEnabled, result)
    }

    private fun requestViaSpecifier(
        ssid: String,
        password: String?,
        timeoutMs: Int,
        savedEnabled: Boolean,
        result: MethodChannel.Result?,
    ) {
        cameraSsid = ssid
        cameraPassword = password
        pendingJoinSsid = ssid
        authErrorSeen = false
        joinInFlight = true
        if (result != null) {
            reacquireAttempts = 0
            reacquireExhausted = false
            savedNetworkReuseTried = false
            registrationOffered = false
            cancelReacquire()
        }
        val cm = connectivityManager
        val specifier = WifiNetworkSpecifier.Builder()
            .setSsid(ssid)
            .apply { if (!password.isNullOrEmpty()) setWpa2Passphrase(password) }
            .build()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifier)
            .build()
        // Honor/EMUI drops third-party Log.d, so the same facts go back to Dart.
        // `authError=1` means the supplicant confirmed an authentication
        // failure; `attempts=N` counts consecutive failures for this SSID.
        fun detail(): String = "specifier=1 saved=$savedEnabled " +
            "visible=${isSsidVisible(ssid)} current=${currentWifiSsid()} " +
            "lease=${dhcpLeaseSeconds()} wifiLock=${wifiLock?.isHeld == true} " +
            "suggestion=$suggestionStatus " +
            "authError=${if (authErrorSeen) 1 else 0} " +
            "attempts=${joinFailureCounts[ssid] ?: 0}"
        var settled = false
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = runOnMainThread {
                if (settled) return@runOnMainThread
                settled = true
                settleJoin()
                // Keep the callback registered: the request itself is what
                // holds the no-internet camera AP up.
                cancelRequestTimeout()
                reacquireAttempts = 0
                reacquireExhausted = false
                clearJoinFailure(ssid)
                boundNetwork = network
                try {
                    cm.bindProcessToNetwork(network)
                    acquireWifiLock()
                    startNetworkSentinel()
                    rememberCameraBssid()
                    // Register the credential with the system once, silently.
                    // This makes the camera AP a legitimate candidate for the
                    // ROM's own network selector, so a later switch away can
                    // be undone by the system without another specifier sheet.
                    registerCameraSuggestion(ssid, password)
                    Log.d(TAG, "camera wifi: specifier connected to $ssid")
                    // Keep the callback alive: unregistering here releases the
                    // request and the system disconnects the camera hotspot.
                    result?.success(
                        joinOutcome(true, "connected", detail(), attempts = 0)
                    )
                    if (result == null) {
                        // 重抢路径没有 Dart 回调，结果会被丢弃；显式通知它，
                        // 否则「其实连上了」界面却停在「未能连上」。
                        eventSink?.success(mapOf("type" to "camera_ready"))
                    }
                } catch (_: SecurityException) {
                    result?.success(
                        joinOutcome(
                            false,
                            "join_failed",
                            detail(),
                            authError = authErrorSeen,
                            attempts = joinFailureCounts[ssid] ?: 0,
                        )
                    )
                }
            }

            override fun onUnavailable() = runOnMainThread {
                if (settled) return@runOnMainThread
                settled = true
                releaseSilentRequest()
                val attempts = recordJoinFailure(ssid)
                val reason = joinFailureReason(ssid)
                settleJoin()
                Log.d(TAG, "camera wifi: specifier unavailable for $ssid ($reason)")
                result?.success(
                    joinOutcome(
                        false,
                        reason,
                        detail(),
                        authError = authErrorSeen,
                        attempts = attempts,
                    )
                )
                if (result == null) scheduleReacquire()
            }

            override fun onLost(network: Network) = runOnMainThread {
                if (boundNetwork == network) {
                    boundNetwork = null
                    try {
                        cm.bindProcessToNetwork(null)
                    } catch (_: SecurityException) {
                        // Ignore.
                    }
                    // The framework dropped the camera AP; win it back.
                    scheduleReacquire()
                }
            }
        }
        // `requestNetwork(request, callback, timeoutMs)` lets the *framework*
        // release the request when the deadline expires **even if a network is
        // already available**; Android then tears down the no-internet camera
        // AP and falls back to the home Wi-Fi. Real-device evidence:
        // 02:16:32 connected to DIRECT-auE1:ILCE-7C, 02:16:42.440 back on
        // "he", after which every PTP transaction timed out and the shutter
        // button spun forever. SonyCompanion uses the no-timeout overload for
        // exactly this reason; we keep the callback registered for the whole
        // session and enforce the join deadline ourselves.
        val timeoutRunnable = Runnable {
            if (settled) return@Runnable
            settled = true
            releaseSilentRequest()
            val attempts = recordJoinFailure(ssid)
            val reason = joinFailureReason(ssid)
            // 截止时间到了、而热点一直看得见 → 这是「确认框没确认 / 相机没
            // 响应」，不是「连不上」：两者的处置文案不同，单独报 timeout。
            val reported = if (reason == "join_failed") "timeout" else reason
            settleJoin()
            Log.d(TAG, "camera wifi: specifier join timeout for $ssid ($reported)")
            result?.success(
                joinOutcome(
                    false,
                    reported,
                    detail(),
                    authError = authErrorSeen,
                    attempts = attempts,
                )
            )
            if (result == null) scheduleReacquire()
        }
        silentRequest = SilentWifiRequest(callback, timeoutRunnable)
        try {
            cm.requestNetwork(request, callback)
            mainHandler.postDelayed(timeoutRunnable, timeoutMs.toLong())
        } catch (e: SecurityException) {
            settled = true
            releaseSilentRequest()
            result?.error("NETWORK_PERMISSION_DENIED", e.message, null)
        }
    }

    /**
     * Last-resort, **user-initiated and one-time**: let the system Wi-Fi
     * settings save [ssid] as a regular saved network.
     *
     * A [WifiNetworkSuggestion] is only a candidate. On Android 12 the
     * framework keeps an internet-capable home Wi-Fi and never switches to a
     * no-internet camera hotspot (`ConnectAttempt: 0` in `dumpsys wifi`), so a
     * silent join can be impossible no matter how correct the password is.
     * `ACTION_WIFI_ADD_NETWORKS` (API 30+) registers the credential as a
     * system network once; afterwards [tryEnableSavedNetwork] can reuse it
     * without any per-tap confirmation dialog. This opens a settings screen,
     * never the `WifiNetworkSpecifier` bottom sheet.
     *
     * Some ROMs (e.g. Honor Android 12) declare `Settings$WifiAddActivity`
     * as `exported=false`, so starting it throws `SecurityException`; we then
     * fall back to the ordinary Wi-Fi settings screen where the user picks the
     * hotspot once and the system saves it as a regular network.
     */
    private fun openWifiAddNetworks(ssid: String, password: String?): Boolean {
        if (Build.VERSION.SDK_INT < 30) return false
        return try {
            val suggestion = WifiNetworkSuggestion.Builder()
                .setSsid(ssid)
                .apply { if (!password.isNullOrEmpty()) setWpa2Passphrase(password) }
                .build()
            val intent = Intent(Settings.ACTION_WIFI_ADD_NETWORKS).apply {
                putParcelableArrayListExtra(
                    Settings.EXTRA_WIFI_NETWORK_LIST,
                    arrayListOf(suggestion)
                )
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            (activity ?: appContext).startActivity(intent)
            true
        } catch (_: Exception) {
            // Some ROMs lack this settings action; fall back to Wi-Fi settings.
            try {
                (activity ?: appContext).startActivity(
                    Intent(Settings.ACTION_WIFI_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    /**
     * Silently registers [ssid] as a system-known Wi-Fi candidate (API 29+).
     *
     * Unlike [openWifiAddNetworks] this starts no Activity. A suggestion is
     * only a candidate -- it never forces Android off an internet-capable AP
     * (that is what [WifiNetworkSpecifier] is for) -- but it does let the ROM's
     * network selector consider the camera hotspot when it re-evaluates, and
     * lets [tryEnableSavedNetwork] reuse a saved configuration on ROMs that
     * expose one. Idempotent per SSID via SharedPreferences.
     */
    private fun registerCameraSuggestion(ssid: String, password: String?) {
        if (Build.VERSION.SDK_INT < 29) return
        val key = KEY_SUGGESTION_REGISTERED_PREFIX + ssid
        if (prefs.getBoolean(key, false)) return
        try {
            val suggestion = WifiNetworkSuggestion.Builder()
                .setSsid(ssid)
                .apply { if (!password.isNullOrEmpty()) setWpa2Passphrase(password) }
                .build()
            val status = wifiManager.addNetworkSuggestions(listOf(suggestion))
            suggestionStatus = status
            if (status == WifiManager.STATUS_NETWORK_SUGGESTIONS_SUCCESS) {
                prefs.edit().putBoolean(key, true).apply()
            }
            Log.d(TAG, "camera wifi: suggestion registration status=$status for $ssid")
        } catch (e: Exception) {
            suggestionStatus = -2
            Log.d(TAG, "camera wifi: suggestion registration failed: ${e.message}")
        }
    }

    /**
     * Reads the remembered password for [ssid].
     *
     * Early builds stored the credential under `suggestion_ssid` /
     * `suggestion_password` (the abandoned `WifiNetworkSuggestion` path).
     * Those orphan keys are migrated to the current `wifi_password:<ssid>`
     * key on first read, so a camera password saved by an older build stays
     * usable instead of being re-entered on every launch.
     */
    private fun readWifiPassword(ssid: String?): String? {
        if (ssid.isNullOrEmpty()) return null
        prefs.getString(passwordKey(ssid), null)?.let { return it }
        val legacySsid = prefs.getString(KEY_LEGACY_SUGGESTION_SSID, null)
        if (legacySsid != ssid) return null
        val legacyPassword = prefs.getString(KEY_LEGACY_SUGGESTION_PASSWORD, null)
            ?: return null
        prefs.edit()
            .putString(passwordKey(ssid), legacyPassword)
            .remove(KEY_LEGACY_SUGGESTION_SSID)
            .remove(KEY_LEGACY_SUGGESTION_PASSWORD)
            .apply()
        return legacyPassword
    }

    /**
     * Forgets the password of [ssid].
     *
     * With `includeLegacy` the abandoned `suggestion_*` keys are removed as
     * well, so a stale legacy password cannot be migrated back on the next
     * launch. Only the app's own prefs are touched: Android's saved-network
     * list, the `WifiNetworkSpecifier` approval and the current Wi-Fi
     * connection stay untouched.
     */
    private fun clearWifiPassword(ssid: String?, includeLegacy: Boolean): Boolean {
        if (ssid.isNullOrEmpty()) return true
        val editor = prefs.edit().remove(passwordKey(ssid))
        if (includeLegacy) {
            editor.remove(KEY_LEGACY_SUGGESTION_SSID)
            editor.remove(KEY_LEGACY_SUGGESTION_PASSWORD)
        }
        editor.apply()
        return true
    }

    /**
     * Listens for the supplicant's authentication-failure broadcast.
     *
     * `WifiManager.SUPPLICANT_STATE_CHANGED_ACTION` and its extras are hidden
     * framework APIs, so the constants are inlined as literals. The action is
     * a protected system broadcast, hence `RECEIVER_EXPORTED` (Android 13+
     * requires an explicit export flag for dynamic receivers).
     */
    private fun registerAuthErrorReceiver() {
        if (authReceiver != null) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent == null) return
                if (intent.action != ACTION_SUPPLICANT_STATE_CHANGED) return
                // Only attribute the failure to a join that is actually running:
                // the same broadcast also fires for the home Wi-Fi.
                val ssid = pendingJoinSsid ?: return
                if (!isAuthenticationFailure(intent)) return
                authErrorSeen = true
                Log.d(TAG, "camera wifi: authentication failure reported for $ssid")
            }
        }
        try {
            val flags = if (Build.VERSION.SDK_INT >= 33) Context.RECEIVER_EXPORTED else 0
            appContext.registerReceiver(
                receiver,
                IntentFilter(ACTION_SUPPLICANT_STATE_CHANGED),
                null,
                mainHandler,
                flags,
            )
            authReceiver = receiver
        } catch (e: Exception) {
            Log.d(TAG, "camera wifi: cannot listen for authentication failures: ${e.message}")
        }
    }

    private fun unregisterAuthReceiver() {
        authReceiver?.let { runCatching { appContext.unregisterReceiver(it) } }
        authReceiver = null
    }

    /** Whether the supplicant broadcast reports an authentication failure. */
    @Suppress("DEPRECATION")
    private fun isAuthenticationFailure(intent: Intent): Boolean {
        val code = readIntExtra(intent, EXTRA_SUPPLICANT_ERROR_CODE, EXTRA_SUPPLICANT_ERROR)
        if (code == SUPPLICANT_ERROR_AUTHENTICATING) return true
        val reason = intent.getStringExtra(EXTRA_SUPPLICANT_ERROR_REASON)
        if (reason != null && reason.contains("AUTHENTICAT", ignoreCase = true)) return true
        return false
    }

    /** Reads an int extra that some ROMs deliver as int, long or string. */
    @Suppress("DEPRECATION")
    private fun readIntExtra(intent: Intent, vararg keys: String): Int {
        val extras = intent.extras ?: return -1
        for (key in keys) {
            when (val value = extras.get(key)) {
                is Int -> return value
                is Long -> return value.toInt()
                is String -> value.toIntOrNull()?.let { return it }
            }
        }
        return -1
    }

    private fun currentWifiSsid(): String? = try {
        wifiManager.connectionInfo?.ssid?.trim('"')?.takeIf {
            it.isNotEmpty() && it != "<unknown ssid>"
        }
    } catch (_: Exception) {
        null
    }

    /** Silent reuse of an already-saved Wi-Fi configuration, when permitted. */
    @Suppress("DEPRECATION")
    private fun tryEnableSavedNetwork(ssid: String): Boolean = try {
        val configs = wifiManager.configuredNetworks ?: return false
        val target = configs.firstOrNull { it.SSID?.trim('"') == ssid } ?: return false
        wifiManager.enableNetwork(target.networkId, true)
    } catch (_: SecurityException) {
        false
    } catch (_: Exception) {
        false
    }

    /** Whether the target hotspot is in the latest scan results. */
    private fun isSsidVisible(ssid: String): Boolean = try {
        wifiManager.scanResults.any { it.SSID?.trim('"') == ssid }
    } catch (_: SecurityException) {
        false
    }

    /**
     * Outcome of a join attempt.
     *
     * `detail` carries the diagnostic facts the ROM drops from `Log.d`, plus
     * `authError=1` when the supplicant confirmed an authentication failure
     * and `attempts=N` with the number of consecutive failures for that SSID.
     * The same two facts are repeated as top-level entries so Dart can read
     * them without parsing the diagnostic string.
     */
    private fun joinOutcome(
        ok: Boolean,
        reason: String,
        detail: String = "",
        authError: Boolean = false,
        attempts: Int = 0,
    ): Map<String, Any> = mapOf(
        "ok" to ok,
        "reason" to reason,
        "detail" to detail,
        "authError" to (if (authError) 1 else 0),
        "attempts" to attempts,
    )

    /** Reason code for a failed join: confirmed auth error first, then visibility. */
    private fun joinFailureReason(ssid: String): String = when {
        authErrorSeen -> "auth_failed"
        isSsidVisible(ssid) -> "join_failed"
        else -> "hotspot_missing"
    }

    /** Counts a consecutive failure for [ssid] and returns the new count. */
    private fun recordJoinFailure(ssid: String): Int {
        val next = (joinFailureCounts[ssid] ?: 0) + 1
        joinFailureCounts[ssid] = next
        return next
    }

    /** Clears the consecutive-failure counter after a successful join. */
    private fun clearJoinFailure(ssid: String) {
        joinFailureCounts.remove(ssid)
    }

    /** Marks the pending join as settled; the auth flag survives until next attempt. */
    private fun settleJoin() {
        joinInFlight = false
        pendingJoinSsid = null
    }

    /** DHCP lease length, to check whether the ~120s drop is IP renewal. */
    @Suppress("DEPRECATION")
    private fun dhcpLeaseSeconds(): Int = try {
        wifiManager.dhcpInfo?.leaseDuration ?: -1
    } catch (_: Exception) {
        -1
    }

    /** Keeps the Wi-Fi radio out of power-save while the camera AP is in use. */
    @Suppress("DEPRECATION")
    private fun acquireWifiLock() {
        val lock = wifiLock
        if (lock != null && lock.isHeld) return
        try {
            val mode = if (Build.VERSION.SDK_INT >= 29) {
                WifiManager.WIFI_MODE_FULL_LOW_LATENCY
            } else {
                WifiManager.WIFI_MODE_FULL_HIGH_PERF
            }
            wifiLock = wifiManager.createWifiLock(mode, "50ni-image-camera").apply {
                setReferenceCounted(true)
                acquire()
            }
        } catch (_: Exception) {
            // Missing permission / unsupported mode: the network request is
            // still the primary mechanism holding the AP up.
        }
    }

    private fun releaseWifiLock() {
        try {
            wifiLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
            // Ignore.
        }
        wifiLock = null
    }

    /**
     * Watchdog on the authoritative SSID. The framework can retire the
     * no-internet AP without a timely `onLost`; asserting the link every few
     * seconds lets us re-acquire immediately instead of waiting for the
     * LiveView poller to exhaust its error budget. Crucially we never
     * re-issue `requestNetwork` while healthy, because that re-shows the
     * system confirmation sheet (observed 03:12:42 NetworkRequestDialogActivity).
     */
    private fun startNetworkSentinel() {
        stopNetworkSentinel()
        val runnable = object : Runnable {
            override fun run() {
                val target = cameraSsid
                if (target == null) {
                    stopNetworkSentinel()
                    return
                }
                if (currentWifiSsid() == target) {
                    reacquireAttempts = 0
                    if (boundNetwork == null) bindCurrentWifiNetwork()
                } else {
                    scheduleReacquire()
                }
                if (sentinelRunnable === this) {
                    mainHandler.postDelayed(this, SENTINEL_INTERVAL_MS)
                }
            }
        }
        sentinelRunnable = runnable
        mainHandler.postDelayed(runnable, SENTINEL_INTERVAL_MS)
    }

    private fun stopNetworkSentinel() {
        sentinelRunnable?.let { mainHandler.removeCallbacks(it) }
        sentinelRunnable = null
    }

    private fun unbindProcessNetwork(): Boolean {
        cancelReacquire()
        stopNetworkSentinel()
        releaseWifiLock()
        cameraSsid = null
        cameraPassword = null
        savedNetworkReuseTried = false
        registrationOffered = false
        releaseSilentRequest()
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

    /**
     * Route-3 recovery ladder. The old behaviour re-issued the specifier on
     * every loss, which pops `NetworkRequestDialogActivity` again; with nobody
     * to approve it the join times out (real-device evidence: 05:45:20 loss,
     * three sheets, 05:45:58 `join timeout`). The ROM's own selector
     * (`HwAutoConnectManager` + `WifiNetworkSelector`, `connectFromUser=false`)
     * is outside the app's control, so recovery is: observe the backoff window
     * -> reuse a saved configuration -> only then request the specifier.
     *
     * The backoff delay is therefore an *observation window* rather than a
     * wait before showing a dialog: if the system has already returned to the
     * camera AP, we only re-bind the process and tell Dart to re-handshake.
     */
    private fun scheduleReacquire() {
        val ssid = cameraSsid ?: return
        // Only one join may be in flight: every extra `requestNetwork` pops
        // the system confirmation sheet again.
        if (joinInFlight || reacquireRunnable != null) return
        if (reacquireAttempts >= MAX_REACQUIRE_ATTEMPTS) {
            if (!reacquireExhausted) {
                reacquireExhausted = true
                Log.d(TAG, "camera wifi: re-acquire gave up for $ssid")
                // Last resort: take the user to the ordinary WLAN settings
                // instead of leaving an unattended specifier approval sheet.
                if (!registrationOffered) {
                    registrationOffered = true
                    openWifiAddNetworks(ssid, cameraPassword)
                }
                eventSink?.success(mapOf("type" to "reacquire_exhausted"))
            }
            return
        }
        reacquireAttempts++
        val runnable = Runnable { runRecoveryStep(ssid) }
        reacquireRunnable = runnable
        mainHandler.postDelayed(runnable, reacquireDelayMs(reacquireAttempts))
    }

    /**
     * One step of the recovery ladder. Never issues a specifier until the
     * silent options have been exhausted.
     */
    private fun runRecoveryStep(ssid: String) {
        reacquireRunnable = null
        val target = cameraSsid ?: return
        if (target != ssid) return
        // (1) The system came back on its own: bind and let Dart re-handshake.
        // `bindProcessToNetwork` is the process-wide equivalent of binding
        // each PTP socket to the camera network, so the pure-Dart transport
        // needs no `bindSocket` call.
        if (currentWifiSsid() == target) {
            if (bindCurrentWifiNetwork()) {
                reacquireAttempts = 0
                reacquireExhausted = false
                savedNetworkReuseTried = false
                eventSink?.success(mapOf("type" to "camera_ready"))
            }
            return
        }
        // (2) Silently re-use a saved configuration, then observe a short
        // window. `enableNetwork` is restricted on Android 10+, so this may
        // return false on most ROMs; that simply falls through to (3).
        if (!savedNetworkReuseTried && tryEnableSavedNetwork(target)) {
            savedNetworkReuseTried = true
            val observe = Runnable { runRecoveryStep(target) }
            reacquireRunnable = observe
            mainHandler.postDelayed(observe, RECOVERY_OBSERVE_MS)
            return
        }
        // (3) Last resort: the already-approved specifier. This is the only
        // step that can pop the system confirmation sheet.
        savedNetworkReuseTried = false
        Log.d(TAG, "camera wifi: re-acquiring $target via specifier (last resort)")
        releaseSilentRequest()
        requestViaSpecifier(target, cameraPassword, DEFAULT_TIMEOUT_MS, false, null)
    }

    /**
     * Backoff for observing a lost camera link: 1.5s, 3s, 6s, 12s, 24s,
     * capped at 30s. A fixed 1.5s retry produced six system confirmation
     * sheets in 38 seconds on the test device. The delay is now an observation
     * window, not a countdown to another dialog.
     */
    private fun reacquireDelayMs(attempt: Int): Long {
        val shift = (attempt - 1).coerceIn(0, 5)
        return (REACQUIRE_DELAY_MS shl shift).coerceAtMost(MAX_REACQUIRE_DELAY_MS)
    }

    private fun cancelReacquire() {
        reacquireRunnable?.let { mainHandler.removeCallbacks(it) }
        reacquireRunnable = null
    }

    /** Cancels only the join deadline, keeping the network request alive. */
    private fun cancelRequestTimeout() {
        silentRequest?.pollRunnable?.let { mainHandler.removeCallbacks(it) }
    }

    private fun releaseSilentRequest() {
        silentRequest?.let { req ->
            req.pollRunnable?.let { mainHandler.removeCallbacks(it) }
            req.callback?.let {
                runCatching { connectivityManager.unregisterNetworkCallback(it) }
            }
        }
        silentRequest = null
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
     * Scans visible Wi-Fi networks and returns
     * `{networks: [{ssid, rssi, bssid}], error?}` sorted by signal strength.
     * Never throws to Dart for expected conditions (permission denied, location
     * disabled, Wi-Fi off); those are reported as an `error` code so the UI can
     * show a readable hint.
     *
     * The scan is **polled** instead of read once. On the Honor Android 12 test
     * device `cmd wifi list-scan-results` showed entries with `Age(sec) 613`,
     * i.e. the system cache had not been refreshed for ten minutes, and a
     * throttled `startScan()` hands back exactly that stale cache. Reading it
     * once after a fixed wait therefore reports "no camera hotspot" for a
     * hotspot that is right there -- the symptom the user described as
     * "需要点两次才能发现相机". We keep polling until the result set changes or
     * the budget runs out.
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
        val before = collectScanResults()
        try {
            wifi.startScan()
        } catch (_: SecurityException) {
            result.success(scanOutcome(emptyList(), "permission_denied"))
            return
        } catch (_: Exception) {
            // Scan throttling or vendor restrictions: the polled cache below
            // still carries whatever the system last saw.
        }
        pollScanResults(result, before, 0)
    }

    /**
     * Polls the scan cache until it changes or the budget runs out.
     *
     * Returns as soon as the result set differs from the pre-scan snapshot, so
     * a hotspot that shows up mid-poll is picked up immediately instead of
     * after the full budget.
     */
    private fun pollScanResults(
        result: MethodChannel.Result,
        before: List<Map<String, Any>>,
        attempt: Int,
    ) {
        val now = collectScanResults()
        val changed = now.size != before.size ||
            now.any { entry ->
                before.none {
                    it["ssid"] == entry["ssid"] && it["rssi"] == entry["rssi"]
                }
            }
        if (changed || attempt >= SCAN_POLL_MAX_ATTEMPTS) {
            result.success(scanOutcome(now, null))
            return
        }
        mainHandler.postDelayed(
            { pollScanResults(result, before, attempt + 1) },
            SCAN_POLL_INTERVAL_MS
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
                    best[ssid] = mapOf(
                        "ssid" to ssid,
                        "rssi" to entry.level,
                        "bssid" to entry.BSSID.orEmpty()
                    )
                }
            }
        } catch (_: SecurityException) {
            // Treated as empty; caller reports location/permission state.
        }
        return best.values.sortedByDescending { it["rssi"] as Int }
    }

    /**
     * SSIDs whose camera password this app remembers (`wifi_password:<ssid>`).
     *
     * The connection flow uses this as a fallback when the scan cache is stale
     * and does not list the camera hotspot: the system specifier finds the
     * access point by itself, so the app must not demand a fresh scan before
     * it may try a known SSID.
     */
    private fun rememberedSsids(): List<String> = prefs.all.keys
        .filter { it.startsWith(KEY_WIFI_PASSWORD_PREFIX) }
        .map { it.removePrefix(KEY_WIFI_PASSWORD_PREFIX) }
        .filter { it.isNotEmpty() }

    /**
     * Stores the BSSID of the access point we are associated with.
     *
     * Sony cameras may change the random part of their hotspot name
     * (`DIRECT-<random>:<model>`); the BSSID stays the same, so remembering
     * it lets the scan recognise the camera even after a rename.
     */
    @Suppress("DEPRECATION")
    private fun rememberCameraBssid() {
        try {
            val bssid = wifiManager.connectionInfo?.bssid ?: return
            if (bssid.isEmpty() || bssid == "02:00:00:00:00:00") return
            prefs.edit().putString(KEY_CAMERA_BSSID, bssid).apply()
        } catch (_: SecurityException) {
            // Location permission missing: no BSSID, the SSID path still works.
        }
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
        cancelReacquire()
        stopNetworkSentinel()
        releaseWifiLock()
        releaseSilentRequest()
        stopNetworkWatcher()
        unregisterAuthReceiver()
        releaseMulticastLock()
        clearActivity()
        boundNetwork?.let { runCatching { connectivityManager.bindProcessToNetwork(null) } }
        boundNetwork = null
        channel.setMethodCallHandler(null)
        networkEvents.setStreamHandler(null)
    }

    private class SilentWifiRequest(
        val callback: ConnectivityManager.NetworkCallback?,
        val pollRunnable: Runnable?,
    )

    companion object {
        private const val TAG = "CameraPlatform"
        private const val CHANNEL_NAME = "dev.fiftyni.image/camera_platform"
        private const val EVENT_CHANNEL_NAME = "dev.fiftyni.image/camera_network_events"
        private const val PREFS_NAME = "fifty_ni_image"
        private const val KEY_GUID = "initiator_guid"
        private const val KEY_WIFI_PASSWORD_PREFIX = "wifi_password:"
        private const val KEY_LEGACY_SUGGESTION_SSID = "suggestion_ssid"
        private const val KEY_LEGACY_SUGGESTION_PASSWORD = "suggestion_password"
        private const val KEY_SUGGESTION_REGISTERED_PREFIX = "suggestion_registered:"
        private const val KEY_CAMERA_BSSID = "camera_bssid"
        // 60 s：系统确认框要等用户点「连接」，20 s 太短会把框连同请求一起注销。
        private const val DEFAULT_TIMEOUT_MS = 60_000
        // 扫描轮询：系统扫描缓存可能十分钟没刷新（真机 `cmd wifi list-scan-results` 的 Age(sec)=613），
        // 单次读取会把「相机就在附近」误报成「没有热点」。按 400 ms 轮询、最多 6 s。
        private const val SCAN_POLL_INTERVAL_MS = 400L
        private const val SCAN_POLL_MAX_ATTEMPTS = 15
        private const val REACQUIRE_DELAY_MS = 1_500L
        private const val MAX_REACQUIRE_DELAY_MS = 30_000L
        private const val MAX_REACQUIRE_ATTEMPTS = 5
        // How long to watch a silent `enableNetwork` before falling through
        // to the specifier. Kept short so a failed silent reuse costs little.
        private const val RECOVERY_OBSERVE_MS = 2_000L
        // Hidden framework constants, inlined because they are not in the
        // public SDK: see registerAuthErrorReceiver().
        private const val ACTION_SUPPLICANT_STATE_CHANGED =
            "android.net.wifi.SUPPLICANT_STATE_CHANGED"
        private const val EXTRA_SUPPLICANT_ERROR = "supplicant_error"
        private const val EXTRA_SUPPLICANT_ERROR_CODE = "supplicant_error_code"
        private const val EXTRA_SUPPLICANT_ERROR_REASON = "supplicant_error_reason"
        private const val SUPPLICANT_ERROR_AUTHENTICATING = 7
        private const val SENTINEL_INTERVAL_MS = 4_000L
        private const val REQUEST_CODE_PERMISSIONS = 0x4E49
        private val GUID_HEX = Regex("^[0-9a-fA-F]{32}$")

        private fun passwordKey(ssid: String) = KEY_WIFI_PASSWORD_PREFIX + ssid
    }
}
