package com.butlerly.butlerly

import android.app.KeyguardManager
import android.content.pm.ApplicationInfo
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.util.AtomicFile
import android.view.View
import android.view.ViewGroup
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files

internal class MobileAppLock(private val activity: MainActivity) {
    private val policyFile by lazy { File(activity.noBackupFilesDir, "app-lock-policy") }
    private val policyPattern = Regex("enrolled-v2:(1|5|15|30):([01])")
    private var foreground = false
    private var active: Challenge? = null
    private var privacyAttached = false
    private var cover: View? = null
    private var privacyEpoch = 0
    private var deviceLockEpoch = 0

    private class Challenge(val id: Int, val reply: MethodChannel.Result) {
        val signal = CancellationSignal()
        var invalidated = false
        val cancelReplies = mutableListOf<MethodChannel.Result>()
    }

    fun resumed() {
        foreground = true
        if (activity.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == true) deviceLocked()
    }

    fun stopped() {
        foreground = false
        conceal()
        active?.let(::invalidate)
    }

    fun deviceLocked() {
        deviceLockEpoch++
        active?.let(::invalidate)
        conceal()
    }

    fun conceal() {
        privacyEpoch++
        if (!privacyAttached || cover != null) return
        val decor = activity.window.decorView as? ViewGroup ?: return
        cover = View(activity).apply {
            setBackgroundColor(android.graphics.Color.BLACK)
            isClickable = true
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }.also { decor.addView(it, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)) }
    }

    private fun reveal(epoch: Int?, result: MethodChannel.Result) {
        val shield = cover
        if (shield == null) {
            result.success(foreground && activity.hasWindowFocus() && privacyEpoch == epoch)
            return
        }
        shield.postOnAnimation {
            shield.postOnAnimation {
                val canReveal = foreground && activity.hasWindowFocus() &&
                    privacyEpoch == epoch && cover === shield
                if (canReveal) {
                    (shield.parent as? ViewGroup)?.removeView(shield)
                    cover = null
                }
                result.success(canReveal)
            }
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "foregroundState" -> {
                privacyAttached = true
                result.success(mapOf("privacy" to privacyEpoch, "deviceLock" to deviceLockEpoch))
            }
            "revealForeground" -> reveal(call.argument<Int>("epoch"), result)
            "readPolicy" -> try {
                result.success(readPolicy())
            } catch (_: IOException) {
                result.error("policy_unavailable", null, null)
            } catch (_: SecurityException) {
                result.error("policy_unavailable", null, null)
            }
            "canEnroll" -> result.success(debuggable() && deviceOwnerAvailable())
            "claimEnrollmentOffer" -> try {
                if (foreground && active == null && debuggable() &&
                    deviceOwnerAvailable() && readPolicy() == "unenrolled") {
                    savePolicy("disabled-v2")
                    result.success(true)
                } else {
                    result.success(false)
                }
            } catch (_: IOException) {
                result.success(false)
            } catch (_: SecurityException) {
                result.success(false)
            }
            "enroll", "authenticate", "changePolicy" -> authorize(call, result)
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
        if (Build.VERSION.SDK_INT < 30) return false
        return activity.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true
    }

    private fun readPolicy(): String {
        val file = AtomicFile(policyFile)
        val policy = try {
            file.openRead().use { input ->
                val raw = StringBuilder()
                var byte = input.read()
                while (byte in 32..126 && raw.length < 32) {
                    raw.append(byte.toChar())
                    byte = input.read()
                }
                if (byte != -1) throw IOException("Invalid App Lock policy")
                raw.toString()
            }
        } catch (error: FileNotFoundException) {
            val candidates = listOf(policyFile, File("$policyFile.bak"), File("$policyFile.new"))
            if (candidates.all { Files.notExists(it.toPath()) }) return "unenrolled"
            throw error
        }
        if (policy == "enrolled-v1") return "enrolled-v2:5:1"
        if (policy == "disabled-v2" || policyPattern.matches(policy)) return policy
        throw IOException("Invalid App Lock policy")
    }

    private fun savePolicy(policy: String) {
        val file = AtomicFile(policyFile)
        val stream = file.startWrite()
        try {
            stream.write(policy.toByteArray(Charsets.US_ASCII))
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (error: IOException) {
            file.failWrite(stream)
            throw error
        }
        if (readPolicy() != policy) throw IOException("App Lock policy was not stored")
    }

    private fun authorize(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id")
        val reason = call.argument<String>("reason")
        if (id == null || reason.isNullOrBlank() || !foreground || active != null || !deviceOwnerAvailable()) {
            result.success(false)
            return
        }
        val challenge = Challenge(id, result)
        try {
            val current = readPolicy()
            val old = policyPattern.matchEntire(current)
            val enroll = call.method == "enroll"
            if ((enroll && (!debuggable() || old != null)) || (!enroll && old == null)) {
                result.success(false)
                return
            }
            val requested = when (call.method) {
                "enroll" -> "enrolled-v2:5:1"
                "changePolicy" -> call.argument<String>("policy")
                else -> null
            }
            if (call.method == "changePolicy") {
                val next = requested?.let(policyPattern::matchEntire)
                if (next == null && requested != "disabled-v2") {
                    result.success(false)
                    return
                }
                if (next != null && old != null &&
                    next.groupValues[1].toInt() <= old.groupValues[1].toInt() &&
                    !(old.groupValues[2] == "1" && next.groupValues[2] == "0")) {
                    if (requested != current) savePolicy(requested!!)
                    result.success(true)
                    return
                }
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
                    finish(challenge, verified = true, expected = current, requested = requested)
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                    finish(challenge, verified = false, expected = current, requested = requested)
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

    private fun finish(challenge: Challenge, verified: Boolean, expected: String, requested: String?) {
        if (active !== challenge) return
        active = null
        val accepted = verified && !challenge.invalidated && foreground
        try {
            if (accepted && readPolicy() == expected) {
                if (requested != null) savePolicy(requested)
                challenge.reply.success(true)
            } else {
                challenge.reply.success(false)
            }
        } catch (_: Exception) {
            challenge.reply.error("policy_unavailable", null, null)
        } finally {
            challenge.cancelReplies.forEach { it.success(null) }
        }
    }
}
