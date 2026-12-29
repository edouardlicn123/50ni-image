package dev.fiftyni.camera_platform

import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * System-glue plugin for 50ni-image.
 *
 * Only Android platform capabilities live here (network binding, MulticastLock,
 * foreground service, MediaStore, permissions, USB MTP, key-value prefs for the
 * persistent initiator GUID). Protocol logic stays in the pure Dart
 * `packages/protocol` package.
 */
class CameraPlatformPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var prefs: SharedPreferences

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        prefs = binding.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        channel = MethodChannel(binding.binaryMessenger, "dev.fiftyni.image/camera_platform")
        channel.setMethodCallHandler(this)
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
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    companion object {
        private const val PREFS_NAME = "fifty_ni_image"
        private const val KEY_GUID = "initiator_guid"
        private val GUID_HEX = Regex("^[0-9a-fA-F]{32}$")
    }
}
