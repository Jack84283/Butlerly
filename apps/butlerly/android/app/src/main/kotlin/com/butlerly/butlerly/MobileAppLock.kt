package com.butlerly.butlerly

import android.app.KeyguardManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.SystemClock
import android.util.AtomicFile
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files

internal class MobileAppLock(private val activity: MainActivity) {
    private val policyFile by lazy { File(activity.noBackupFilesDir, "app-lock-policy") }
    private val policyPattern = Regex("enrolled-v2:(1|5|15|30):([01])")
    private var acceptanceEnrollmentEnabled = false
    private var foreground = false
    private var active: Challenge? = null
    private var privacyAttached = false
    private var cover: View? = null
    private var privacyEpoch = 0
    private var deviceLockEpoch = 0
    private var expectedAttempt: Int? = null
    private var retryButton: Button? = null
    private val showRetry = Runnable {
        if (foreground && activity.hasWindowFocus()) retryButton?.visibility = View.VISIBLE
    }
    private var coverLogo: Bitmap? = null
    private var coverBackground: Int? = null
    private var coverForeground: Int? = null
    private var coverTitle = "Butlerly"
    private var coverTitleSize = 36f
    private var coverTagline = "YOUR MONEY. YOUR DEVICE. YOUR CONTROL."
    private var coverTaglineColor: Int? = null
    private var coverTaglineSize = 14f
    private var retryLabel = "Try again"
    private var contentAccessibility: Int? = null
    private var resumedAt = 0L
    private lateinit var channel: MethodChannel

    private class Challenge(val id: Int, val reply: MethodChannel.Result) {
        val signal = CancellationSignal()
        var invalidated = false
        val cancelReplies = mutableListOf<MethodChannel.Result>()
    }

    fun register(engine: FlutterEngine) {
        val launchMark = FlutterInjector.instance().flutterLoader()
            .getLookupKeyForAsset("assets/branding/butlerly_258_abacus_transparent.png")
        coverLogo = try {
            activity.assets.open(launchMark).use {
                BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = 2 })
            }
        } catch (_: IOException) {
            null
        }
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "butlerly/app_lock")
        channel.setMethodCallHandler(::handle)
        engine.platformViewsController.registry.registerViewFactory(
            "butlerly/app_lock_frame",
            object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                    val values = args as? Map<*, *>
                    val epoch = values?.get("epoch") as? Int
                    val attempt = values?.get("attempt") as? Int
                    val marker = object : View(context) {
                        init {
                            setWillNotDraw(false)
                            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
                        }

                        override fun onDraw(canvas: Canvas) {
                            super.onDraw(canvas)
                            // With hybrid composition this view is drawn only
                            // after Flutter has acquired the submitted frame.
                            post {
                                if (isAttachedToWindow) presentFrame(epoch, attempt)
                            }
                        }
                    }
                    return object : PlatformView {
                        override fun getView(): View = marker
                        override fun dispose() {}
                    }
                }
            },
        )
    }

    fun resumed() {
        foreground = true
        resumedAt = SystemClock.elapsedRealtime()
        trace("activity resumed")
        if (activity.getSystemService(KeyguardManager::class.java)?.isDeviceLocked == true) deviceLocked()
        updateRetry()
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

    fun focusChanged(hasFocus: Boolean) {
        if (!hasFocus) {
            conceal()
        } else {
            trace("window focused")
            updateRetry()
        }
    }

    private fun updateRetry() {
        val button = retryButton ?: return
        button.removeCallbacks(showRetry)
        button.visibility = View.INVISIBLE
        if (foreground && activity.hasWindowFocus()) {
            // Recovery affordance only. Never use a timeout to reveal a frame.
            button.postDelayed(showRetry, 2_000)
        }
    }

    private fun conceal() {
        privacyEpoch++
        expectedAttempt = null
        updateRetry()
        if (!privacyAttached || cover != null) return
        val decor = activity.window.decorView as? ViewGroup ?: return
        val content = decor.findViewById<View>(android.R.id.content)
        contentAccessibility = content?.importantForAccessibility
        content?.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
        val night = activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
            Configuration.UI_MODE_NIGHT_YES
        val background = coverBackground ?: if (night) Color.rgb(20, 24, 31) else Color.WHITE
        val foregroundColor = coverForeground ?: if (night) Color.WHITE else Color.rgb(21, 30, 43)
        val density = activity.resources.displayMetrics.density
        val stack = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            addView(ImageView(activity).apply {
                coverLogo?.let(::setImageBitmap) ?: setImageResource(R.mipmap.ic_launcher)
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            }, LinearLayout.LayoutParams((80 * density).toInt(), (80 * density).toInt()))
            addView(TextView(activity).apply {
                text = coverTitle
                textSize = coverTitleSize
                typeface = Typeface.SERIF
                gravity = Gravity.CENTER
                setTextColor(foregroundColor)
            }, LinearLayout.LayoutParams(-2, -2).apply { topMargin = (24 * density).toInt() })
            addView(TextView(activity).apply {
                text = coverTagline
                textSize = coverTaglineSize
                typeface = Typeface.SERIF
                gravity = Gravity.CENTER
                setTextColor(coverTaglineColor ?: foregroundColor)
                val inset = (24 * density).toInt()
                setPadding(inset, 0, inset, 0)
            }, LinearLayout.LayoutParams(-2, -2).apply { topMargin = (8 * density).toInt() })
        }
        retryButton = Button(activity).apply {
            text = retryLabel
            visibility = View.INVISIBLE
            setOnClickListener {
                if (this@MobileAppLock.foreground && activity.hasWindowFocus() && cover != null) {
                    updateRetry()
                    channel.invokeMethod("retryForeground", null)
                }
            }
        }
        cover = FrameLayout(activity).apply {
            setBackgroundColor(background)
            isClickable = true
            addView(stack, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
            addView(retryButton, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
                bottomMargin = (64 * density).toInt()
            })
        }.also { decor.addView(it, ViewGroup.LayoutParams(-1, -1)) }
        trace("cover installed")
    }

    private fun presentFrame(epoch: Int?, attempt: Int?) {
        val shield = cover ?: return
        if (!foreground || !activity.hasWindowFocus() ||
            epoch != privacyEpoch || attempt == null || attempt != expectedAttempt) return
        trace("safe frame accepted")
        (shield.parent as? ViewGroup)?.removeView(shield)
        cover = null
        retryButton?.removeCallbacks(showRetry)
        retryButton = null
        expectedAttempt = null
        contentAccessibility?.let { previous ->
            activity.findViewById<View>(android.R.id.content)?.importantForAccessibility = previous
        }
        contentAccessibility = null
        channel.invokeMethod("safeFramePresented", attempt)
    }

    private fun trace(event: String) {
        if (debuggable()) {
            val now = SystemClock.elapsedRealtime()
            Log.d("ButlerlyAppLock", "$event epoch=$privacyEpoch elapsedMs=$now sinceResumeMs=${now - resumedAt}")
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "foregroundState" -> {
                privacyAttached = true
                expectedAttempt = call.argument<Int>("attempt")
                trace("workspace state read")
                result.success(mapOf(
                    "privacy" to privacyEpoch,
                    "deviceLock" to deviceLockEpoch,
                    "covered" to (cover != null),
                ))
            }
            "configurePrivacyCover" -> {
                coverBackground = call.argument<Number>("background")?.toInt()
                coverForeground = call.argument<Number>("foreground")?.toInt()
                coverTitle = call.argument<String>("title") ?: coverTitle
                coverTitleSize = call.argument<Number>("titleSize")?.toFloat() ?: coverTitleSize
                coverTagline = call.argument<String>("tagline") ?: coverTagline
                coverTaglineColor = call.argument<Number>("taglineColor")?.toInt()
                coverTaglineSize = call.argument<Number>("taglineSize")?.toFloat() ?: coverTaglineSize
                retryLabel = call.argument<String>("retry") ?: retryLabel
                result.success(null)
            }
            "readPolicy" -> try {
                result.success(readPolicy())
            } catch (_: IOException) {
                result.error("policy_unavailable", null, null)
            } catch (_: SecurityException) {
                result.error("policy_unavailable", null, null)
            }
            "enableAcceptanceEnrollment" -> {
                // The bundled Dart entrypoint opts in from its compile-time define.
                acceptanceEnrollmentEnabled = true
                result.success(null)
            }
            "enrollmentAvailability" -> result.success(when {
                !acceptanceEnrollmentEnabled -> "unavailable"
                Build.VERSION.SDK_INT < 30 -> "unsupported"
                deviceOwnerAvailable() -> "available"
                else -> "deviceCredential"
            })
            "claimEnrollmentOffer" -> try {
                if (foreground && active == null && acceptanceEnrollmentEnabled &&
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
            if ((enroll && (!acceptanceEnrollmentEnabled || old != null)) || (!enroll && old == null)) {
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
