package com.dulcegestion.mobile

import android.app.Activity
import android.content.Intent
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Manejador modular para el canal `dulcegestion/native_payment`.
 *
 * Responsabilidades:
 * - Activar/desactivar `FLAG_SECURE` en pantallas financieras sensibles.
 * - Inicializar `MercadoPagoSDK` con la `public_key` autorizada por el backend.
 * - Lanzar `MercadoPagoCardCaptureActivity` (Compose + `PCIFieldState`) y devolver
 *   exclusivamente el `token` efímero (nunca PAN ni CVV).
 */
class NativePaymentChannelHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private var pendingCaptureResult: MethodChannel.Result? = null
    private var pendingChallengeResult: MethodChannel.Result? = null
    private var pendingChallengeSession: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method in setOf("initializeSdk","launchSecureCardCapture","presentThreeDsChallenge") && BuildConfig.FLAVOR !in SANDBOX_FLAVORS) {
            result.error("disabled", "Captura no habilitada", null)
            return
        }
        when (call.method) {
            "setSecureScreen" -> {
                val enabled = (call.arguments as? Boolean) ?: false
                activity.runOnUiThread {
                    if (enabled) {
                        activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(enabled)
                }
            }
            "initializeSdk" -> {
                val publicKey = (call.arguments as? String)?.trim().orEmpty()
                if (publicKey.isEmpty()) {
                    result.error("missing_public_key", "Falta public_key autorizada por el backend.", null)
                    return
                }
                try {
                    val ok = MercadoPagoSdkBridge.initialize(activity, publicKey)
                    result.success(ok)
                } catch (e: Exception) {
                    result.error("sdk_init_failed", "Error al inicializar Mercado Pago SDK.", null)
                }
            }
            "launchSecureCardCapture" -> {
                if (pendingCaptureResult != null) {
                    result.error("busy", "Ya existe una captura segura en curso.", null)
                    return
                }
                val args = call.arguments as? Map<*, *>
                val publicKey = (args?.get("publicKey") as? String)?.trim().orEmpty()
                val mode = (args?.get("mode") as? String)?.trim().orEmpty()
                val amountLabel = (args?.get("amountLabel") as? String)?.trim().orEmpty()
                val sdkCardId = (args?.get("sdkCardId") as? String)?.trim().orEmpty()
                val lastFour = (args?.get("lastFour") as? String)?.trim().orEmpty()
                val offerSave = args?.get("offerSave") == true

                if (publicKey.isEmpty()) {
                    result.error("missing_public_key", "Falta public_key autorizada por el backend.", null)
                    return
                }
                pendingCaptureResult = result
                val intent = Intent(activity, MercadoPagoCardCaptureActivity::class.java).apply {
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_PUBLIC_KEY, publicKey)
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_MODE, mode)
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_AMOUNT_LABEL, amountLabel)
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_SDK_CARD_ID, sdkCardId)
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_LAST_FOUR, lastFour)
                    putExtra(MercadoPagoCardCaptureActivity.EXTRA_OFFER_SAVE, offerSave)
                }
                @Suppress("DEPRECATION")
                try {
                    activity.startActivityForResult(intent, MercadoPagoCardCaptureActivity.REQUEST_CODE)
                } catch (_: Exception) {
                    pendingCaptureResult = null
                    result.error("capture_unavailable", "Captura no disponible", null)
                }
            }
            "presentThreeDsChallenge" -> {
                if (pendingChallengeResult != null) {
                    result.error("busy", "Ya existe una verificación bancaria en curso.", null)
                    return
                }
                val args = call.arguments as? Map<*, *>
                val html = args?.get("html") as? String
                val expiresAt = (args?.get("expiresAtEpochMs") as? Number)?.toLong()
                val headers = (args?.get("headers") as? Map<*, *>)
                    ?.mapNotNull { (k, v) -> if (k is String && v is String) k to v else null }
                    ?.toMap()
                val session = if (html == null || expiresAt == null || headers == null) null
                    else ThreeDsChallengeActivity.stage(html, headers, expiresAt)
                if (session == null) {
                    result.error("invalid", "Desafío no verificable.", null)
                    return
                }
                pendingChallengeResult = result
                pendingChallengeSession = session
                val intent = Intent(activity, ThreeDsChallengeActivity::class.java)
                    .putExtra(ThreeDsChallengeActivity.EXTRA_SESSION, session)
                @Suppress("DEPRECATION")
                try {
                    activity.startActivityForResult(intent, ThreeDsChallengeActivity.REQUEST_CODE)
                } catch (_: Exception) {
                    ThreeDsChallengeActivity.discard(session)
                    pendingChallengeResult = null
                    pendingChallengeSession = null
                    result.error("unsupported", "Verificación no disponible.", null)
                }
            }
            "getEnvironmentInfo" -> {
                result.success(
                    mapOf(
                        "packageName" to activity.packageName,
                        "flavor" to BuildConfig.FLAVOR,
                        "flavorEnv" to BuildConfig.FLAVOR_ENV,
                        "applicationId" to BuildConfig.APPLICATION_ID,
                        "authorizedApiUrl" to BuildConfig.AUTHORIZED_API_URL,
                        "versionName" to BuildConfig.VERSION_NAME,
                        "versionCode" to BuildConfig.VERSION_CODE,
                    ),
                )
            }
            "getCapabilities" -> {
                result.success(
                    mapOf(
                        "sdkAvailable" to true,
                        "sdkVersion" to "1.0.4",
                        "sdkInitialized" to MercadoPagoSdkBridge.isInitialized(),
                        "secureScreenSupported" to true,
                        // Vista segura 3DS incluida solo en Staging, pendiente de homologación.
                        "threeDsSupported" to (BuildConfig.FLAVOR in SANDBOX_FLAVORS),
                        "platform" to "android",
                    ),
                )
            }
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == ThreeDsChallengeActivity.REQUEST_CODE) {
            val pending = pendingChallengeResult ?: return true
            pendingChallengeSession?.let(ThreeDsChallengeActivity::discard)
            pendingChallengeResult = null
            pendingChallengeSession = null
            // Cualquier resultado solo inicia una consulta en Flutter.
            val outcome = data?.getStringExtra(ThreeDsChallengeActivity.RESULT_OUTCOME)
                ?: ThreeDsChallengeActivity.OUTCOME_CLOSED
            pending.success(outcome)
            return true
        }
        if (requestCode != MercadoPagoCardCaptureActivity.REQUEST_CODE) return false
        val pending = pendingCaptureResult ?: return true
        pendingCaptureResult = null
        if (resultCode == Activity.RESULT_OK && data != null) {
            val token = data.getStringExtra(MercadoPagoCardCaptureActivity.RESULT_TOKEN).orEmpty()
            val brand = data.getStringExtra(MercadoPagoCardCaptureActivity.RESULT_BRAND).orEmpty()
            val mode = data.getStringExtra(MercadoPagoCardCaptureActivity.RESULT_MODE).orEmpty()
            val saveToken = data.getStringExtra(MercadoPagoCardCaptureActivity.RESULT_SAVE_TOKEN).orEmpty()
            data.removeExtra(MercadoPagoCardCaptureActivity.RESULT_TOKEN)
            data.removeExtra(MercadoPagoCardCaptureActivity.RESULT_SAVE_TOKEN)
            if (token.isNotEmpty()) {
                val payload = mutableMapOf("token" to token, "brand" to brand, "type" to data.getStringExtra("type"), "mode" to mode)
                if (saveToken.isNotEmpty()) payload["saveToken"] = saveToken
                pending.success(payload)
            } else {
                pending.error("empty_token", "No se recibió un token válido del SDK.", null)
            }
        } else if (data?.getBooleanExtra(MercadoPagoCardCaptureActivity.RESULT_UNAVAILABLE, false) == true) {
            pending.error("capture_unavailable", "No se pudo abrir el formulario seguro de tarjeta.", null)
        } else {
            pending.error("cancelled", "Captura de tarjeta cancelada por el usuario.", null)
        }
        return true
    }

    fun dispose() {
        pendingCaptureResult?.error("cancelled", "Canal cerrado.", null)
        pendingCaptureResult = null
        pendingChallengeSession?.let(ThreeDsChallengeActivity::discard)
        pendingChallengeSession = null
        pendingChallengeResult?.success(ThreeDsChallengeActivity.OUTCOME_CLOSED)
        pendingChallengeResult = null
        channel.setMethodCallHandler(null)
    }

    companion object {
        const val CHANNEL_NAME = "dulcegestion/native_payment"
    }
}
