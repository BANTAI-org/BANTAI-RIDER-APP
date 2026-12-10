package com.example.banta_rider_app

import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.cloudflare.realtimekit.RealtimeKitClient
import com.cloudflare.realtimekit.RealtimeKitMeetingBuilder
import com.cloudflare.realtimekit.models.RtkMeetingInfo
import com.cloudflare.realtimekit.self.errors.AudioError
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var voiceClient: RealtimeKitClient? = null
    private var pendingMicPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bantai/hotspot_settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bantai/realtimekit_voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestMicrophonePermission" -> requestMicrophonePermission(result)
                    "join" -> joinVoiceCall(call.argument<String>("authToken"), result)
                    "setMuted" -> setVoiceMuted(call.argument<Boolean>("muted"), result)
                    "leave" -> leaveVoiceCall(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestMicrophonePermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, android.Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (pendingMicPermissionResult != null) {
            result.error("MICROPHONE_PERMISSION", "A permission request is already active.", null)
            return
        }

        pendingMicPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(android.Manifest.permission.RECORD_AUDIO),
            MICROPHONE_PERMISSION_REQUEST,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MICROPHONE_PERMISSION_REQUEST) return

        val result = pendingMicPermissionResult
        pendingMicPermissionResult = null
        result?.success(
            grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED,
        )
    }

    private fun joinVoiceCall(authToken: String?, result: MethodChannel.Result) {
        if (authToken.isNullOrBlank()) {
            result.error("VOICE_TOKEN", "A participant token is required.", null)
            return
        }
        if (voiceClient != null) {
            result.error("VOICE_ACTIVE", "A voice session is already active.", null)
            return
        }

        try {
            val client = RealtimeKitMeetingBuilder.build(this)
            voiceClient = client
            client.init(
                RtkMeetingInfo(
                    authToken = authToken,
                    enableAudio = true,
                    enableVideo = false,
                ),
                onSuccess = {
                    client.joinRoom(
                        onSuccess = { runOnUiThread { result.success(mapOf("joined" to true)) } },
                        onFailure = { error -> failVoiceJoin(client, error, result) },
                    )
                },
                onFailure = { error -> failVoiceJoin(client, error, result) },
            )
        } catch (error: Exception) {
            voiceClient = null
            result.error("VOICE_INIT", error.message, error.toString())
        }
    }

    private fun failVoiceJoin(
        client: RealtimeKitClient,
        error: com.cloudflare.realtimekit.errors.MeetingError,
        result: MethodChannel.Result,
    ) {
        if (voiceClient === client) voiceClient = null
        client.release({}, {})
        runOnUiThread {
            result.error("VOICE_JOIN", error.message, error.code)
        }
    }

    private fun setVoiceMuted(muted: Boolean?, result: MethodChannel.Result) {
        val client = voiceClient
        if (client == null) {
            result.error("VOICE_INACTIVE", "Join a voice session first.", null)
            return
        }
        if (muted == null) {
            result.error("VOICE_MUTE", "A mute state is required.", null)
            return
        }

        val completion: (AudioError?) -> Unit = { error ->
            runOnUiThread {
                if (error == null) {
                    result.success(mapOf("muted" to muted))
                } else {
                    result.error("VOICE_AUDIO", error.message, error.code)
                }
            }
        }
        if (muted) client.localUser.disableAudio(completion)
        else client.localUser.enableAudio(completion)
    }

    private fun leaveVoiceCall(result: MethodChannel.Result) {
        val client = voiceClient
        if (client == null) {
            result.success(null)
            return
        }
        client.leaveRoom(
            onSuccess = {
                client.release(
                    onSuccess = {
                        if (voiceClient === client) voiceClient = null
                        runOnUiThread { result.success(null) }
                    },
                    onFailure = { error ->
                        if (voiceClient === client) voiceClient = null
                        runOnUiThread {
                            result.error("VOICE_RELEASE", error.message, error.code)
                        }
                    },
                )
            },
            onFailure = { error ->
                client.release({}, {})
                if (voiceClient === client) voiceClient = null
                runOnUiThread {
                    result.error("VOICE_LEAVE", error.message, error.code)
                }
            },
        )
    }

    override fun onDestroy() {
        pendingMicPermissionResult?.error(
            "MICROPHONE_PERMISSION",
            "The activity was destroyed before permission was resolved.",
            null,
        )
        pendingMicPermissionResult = null
        voiceClient?.let { client ->
            voiceClient = null
            client.leaveRoom(
                onSuccess = { client.release({}, {}) },
                onFailure = { client.release({}, {}) },
            )
        }
        super.onDestroy()
    }

    private companion object {
        const val MICROPHONE_PERMISSION_REQUEST = 7284
    }
}
