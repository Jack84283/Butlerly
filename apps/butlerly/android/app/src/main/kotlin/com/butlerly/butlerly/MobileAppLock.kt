package com.butlerly.butlerly

import android.app.KeyguardManager
import android.content.pm.ApplicationInfo
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files

internal class MobileAppLock(private val activity: MainActivity) {
    private val policyFile by lazy { File(activity.noBackupFilesDir, "app-lock-policy") }
    private val marker = "enrolled-v1".toByteArray(Charsets.UTF_8)
    private var foreground = false
    private var active: Challenge? = null

    private class Challenge(val id: Int, val reply: MethodChannel.Result) {
        val signal = CancellationSignal()
        var invalidated = false
        val cancelReplies = mutableListOf<MethodChannel.Result>()
    }

    fun resumed() { foreground = true }

    fun stopped() {
        foreground = false
        active?.let(::invalidate)
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "readPolicy" -> try {
                result.success(if (isEnrolled()) "enrolled-v1" else "unenrolled")
            } catch (_: IOException) {
                result.error("policy_unavailable", null, null)
            } catch (_: SecurityException) {
                result.error("policy_unavailable", null, null)
            }
            "canEnroll" -> result.success(debuggable() && deviceOwnerAvailable())
            "enroll", "authenticate" -> authenticate(call, result, enroll = call.method == "enroll")
            "cancel" -> {
                val challenge = active
                if (challenge == null || challenge.id != call.argument<Int>("id")) {
                    result.success(null)
                } else {
                    challenge.cancelReplies.add(result)
                    invalidate(challenge)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun debuggable() = activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0

    private fun deviceOwnerAvailable(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return false
        return activity.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true
    }

    private fun isEnrolled(): Boolean {
        val file = AtomicFile(policyFile)
        try {
            file.openRead().use { input ->
                for (expected in marker) {
                    if (input.read() != (expected.toInt() and 0xff)) {
                        throw IOException("Invalid App Lock policy")
                    }
                }
                if (input.read() != -1) throw IOException("Invalid App Lock policy")
            }
        } catch (error: FileNotFoundException) {
            val candidates = listOf(policyFile, File("$policyFile.bak"), File("$policyFile.new"))
            if (candidates.all { Files.notExists(it.toPath()) }) return false
            throw error
        }
        return true
    }

    private fun saveEnrollment() {
        val file = AtomicFile(policyFile)
        val stream = file.startWrite()
        try {
            stream.write(marker)
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (error: IOException) {
            file.failWrite(stream)
            throw error
        }
        if (!isEnrolled()) throw IOException("App Lock policy was not stored")
    }

    private fun authenticate(call: MethodCall, result: MethodChannel.Result, enroll: Boolean) {
        val id = call.argument<Int>("id")
        val reason = call.argument<String>("reason")
        if (id == null || reason.isNullOrBlank() || !foreground || active != null ||
            !deviceOwnerAvailable() || (enroll && !debuggable())
        ) {
            result.success(false)
            return
        }
        val challenge = Challenge(id, result)
        try {
            if (isEnrolled() == enroll) {
                result.success(false)
                return
            }
            val prompt = BiometricPrompt.Builder(activity)
                .setTitle(reason)
                .setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_STRONG or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                )
                .build()
            active = challenge
            prompt.authenticate(challenge.signal, activity.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) {
                    finish(challenge, verified = true, enroll = enroll)
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                    finish(challenge, verified = false, enroll = enroll)
                }
            })
        } catch (_: Exception) {
            if (active === challenge) active = null
            result.error("authentication_unavailable", null, null)
        }
    }

    private fun invalidate(challenge: Challenge) {
        if (challenge.invalidated) return
        challenge.invalidated = true
        challenge.signal.cancel()
    }

    private fun finish(challenge: Challenge, verified: Boolean, enroll: Boolean) {
        if (active !== challenge) return
        active = null
        val accepted = verified && !challenge.invalidated && foreground
        try {
            if (accepted && enroll) saveEnrollment()
            challenge.reply.success(accepted)
        } catch (_: Exception) {
            challenge.reply.error("policy_unavailable", null, null)
        } finally {
            challenge.cancelReplies.forEach { it.success(null) }
        }
    }
}
