package com.dulcegestion.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsIntent
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class MainActivity : FlutterActivity() {
    private val locationManager by lazy { getSystemService(LocationManager::class.java) }
    private val handler = Handler(Looper.getMainLooper())
    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var pending: MethodChannel.Result? = null
    private var listener: LocationListener? = null
    private val timeout = Runnable { finish("timeout") }
    private val requestId = 271
    private var locationChannel: MethodChannel? = null
    private var checkoutChannel: MethodChannel? = null
    private var googleAuthChannel: MethodChannel? = null
    private var nativePaymentHandler: NativePaymentChannelHandler? = null
    private var receiptExportHandler: ReceiptExportChannelHandler? = null

    private val allowedMercadoPagoHosts = setOf(
        "www.mercadopago.com.mx",
        "www.mercadopago.com",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        checkoutChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dulcegestion/checkout",
        )
        checkoutChannel?.setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val rawUrl = when (val args = call.arguments) {
                is String -> args
                is Map<*, *> -> args["url"] as? String
                else -> null
            }
            val preferCustomTabs = when (val args = call.arguments) {
                is Map<*, *> -> (args["preferCustomTabs"] as? Boolean) ?: true
                else -> true
            }
            val uri = rawUrl?.let(Uri::parse)
            val host = uri?.host?.lowercase()
            if (uri == null ||
                uri.scheme != "https" ||
                !uri.userInfo.isNullOrEmpty() ||
                uri.port != -1 ||
                host == null ||
                host !in allowedMercadoPagoHosts ||
                (uri.path?.length ?: 0) < 2
            ) {
                result.error("invalid_url", "URL de Mercado Pago no autorizada.", null)
                return@setMethodCallHandler
            }

            if (preferCustomTabs) {
                try {
                    val colorParams = CustomTabColorSchemeParams.Builder()
                        .setToolbarColor(0xFF6D0D1A.toInt())
                        .build()
                    val customTabsIntent = CustomTabsIntent.Builder()
                        .setDefaultColorSchemeParams(colorParams)
                        .setShowTitle(true)
                        .setUrlBarHidingEnabled(false)
                        .build()
                    customTabsIntent.launchUrl(this, uri)
                    result.success(mapOf("launched" to true, "mode" to "custom_tabs"))
                    return@setMethodCallHandler
                } catch (_: Exception) {
                    // Fallback al navegador externo estándar si Custom Tabs no está disponible.
                }
            }

            try {
                val browserIntent = Intent(Intent.ACTION_VIEW, uri)
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                if (browserIntent.resolveActivity(packageManager) == null) {
                    result.error(
                        "no_browser",
                        "No se encontró un navegador compatible para abrir el checkout.",
                        null,
                    )
                    return@setMethodCallHandler
                }
                startActivity(browserIntent)
                result.success(mapOf("launched" to true, "mode" to "external_browser"))
            } catch (e: Exception) {
                result.error(
                    "launch_failed",
                    e.localizedMessage ?: "No fue posible abrir Mercado Pago.",
                    null,
                )
            }
        }

        googleAuthChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dulcegestion/google_auth",
        )
        googleAuthChannel?.setMethodCallHandler { call, result ->
            if (BuildConfig.FLAVOR !in setOf("production", "demo") || packageName != "com.dulcegestion.mobile") {
                result.error("disabled", "Google no disponible", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "signIn" -> {
                    val args = call.arguments as? Map<*, *>
                    val serverClientId = (args?.get("serverClientId") as? String)?.trim()
                    val nonce = (args?.get("nonce") as? String)?.trim()
                    if (serverClientId.isNullOrEmpty() || nonce.isNullOrEmpty()) {
                        result.error(
                            "missing_config",
                            "Falta configurar GOOGLE_WEB_CLIENT_ID o el nonce del servidor.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    signInWithGoogle(serverClientId, nonce, result)
                }
                "signOut" -> {
                    mainScope.launch {
                        try {
                            CredentialManager.create(this@MainActivity)
                                .clearCredentialState(ClearCredentialStateRequest())
                            result.success(null)
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        locationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dulcegestion/delivery_location",
        )
        locationChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getLocation" -> start(result)
                "search", "reverse" -> {
                    val query = call.arguments as? String
                    val latitude = ((call.arguments as? Map<*, *>)?.get("lat") as? Number)?.toDouble()
                    val longitude = ((call.arguments as? Map<*, *>)?.get("lon") as? Number)?.toDouble()
                    val reverse = call.method == "reverse"
                    if ((!reverse && query.isNullOrBlank()) || (reverse && (latitude == null || longitude == null)) || !android.location.Geocoder.isPresent()) {
                        result.error("unavailable", null, null)
                    } else Thread {
                        try {
                            @Suppress("DEPRECATION")
                            val geocoder = android.location.Geocoder(this, java.util.Locale.forLanguageTag("es-MX"))
                            @Suppress("DEPRECATION")
                            val rows = (if (reverse) geocoder.getFromLocation(latitude!!, longitude!!, 1)
                                else geocoder.getFromLocationName(query!!.take(250), 5)).orEmpty()
                                .filter { it.hasLatitude() && it.hasLongitude() }
                                .map { place ->
                                    // Componentes estructurados tal como los devuelve el
                                    // geocodificador; los ausentes quedan nulos y nunca se infieren.
                                    mapOf(
                                        "label" to place.getAddressLine(0),
                                        "lat" to place.latitude,
                                        "lon" to place.longitude,
                                        "street" to place.thoroughfare,
                                        "number" to place.subThoroughfare,
                                        "neighborhood" to place.subLocality,
                                        "locality" to place.locality,
                                        "municipality" to place.subAdminArea,
                                        "state" to place.adminArea,
                                        "postalCode" to place.postalCode,
                                        "countryCode" to place.countryCode,
                                    )
                                }
                            runOnUiThread { result.success(rows) }
                        } catch (_: Exception) { runOnUiThread { result.error("unavailable", null, null) } }
                    }.start()
                }
                "cancel" -> {
                    finish("cancelled")
                    result.success(null)
                }
                "openSettings" -> {
                    val intent = if (call.arguments == "disabled") {
                        Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    }
                    try {
                        startActivity(intent)
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("unavailable", null, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        nativePaymentHandler = NativePaymentChannelHandler(
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
        receiptExportHandler = ReceiptExportChannelHandler(
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    private fun signInWithGoogle(
        serverClientId: String,
        nonce: String,
        result: MethodChannel.Result,
    ) {
        val credentialManager = CredentialManager.create(this)
        val googleIdOption = GetGoogleIdOption.Builder()
            .setFilterByAuthorizedAccounts(false)
            .setServerClientId(serverClientId)
            .setAutoSelectEnabled(false)
            .setNonce(nonce)
            .build()

        val request = GetCredentialRequest.Builder()
            .addCredentialOption(googleIdOption)
            .build()

        mainScope.launch {
            try {
                val response = credentialManager.getCredential(
                    context = this@MainActivity,
                    request = request,
                )
                val credential = response.credential
                if (credential is CustomCredential &&
                    credential.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                ) {
                    val googleCredential = GoogleIdTokenCredential.createFrom(credential.data)
                    result.success(
                        mapOf(
                            "idToken" to googleCredential.idToken,
                            "email" to googleCredential.id,
                            "displayName" to googleCredential.displayName,
                            "givenName" to googleCredential.givenName,
                            "familyName" to googleCredential.familyName,
                        ),
                    )
                } else {
                    result.error(
                        "unexpected_credential",
                        "No se recibió una credencial de Google válida.",
                        null,
                    )
                }
            } catch (_: GetCredentialCancellationException) {
                result.error("cancelled", "Inicio de sesión cancelado por el usuario.", null)
            } catch (_: NoCredentialException) {
                result.error(
                    "no_credentials",
                    "No se encontró una cuenta de Google disponible en este dispositivo.",
                    null,
                )
            } catch (_: GoogleIdTokenParsingException) {
                result.error(
                    "invalid_token",
                    "No fue posible leer la credencial devuelta por Google.",
                    null,
                )
            } catch (e: GetCredentialException) {
                result.error(
                    "credential_error",
                    e.errorMessage?.toString() ?: "Error al autenticar con Google.",
                    null,
                )
            } catch (e: Exception) {
                result.error(
                    "credential_error",
                    e.localizedMessage ?: "Error inesperado al autenticar con Google.",
                    null,
                )
            }
        }
    }

    private fun hasPermission(permission: String): Boolean =
        checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun start(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        pending = result
        if (hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ||
            hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)) {
            locate()
        } else {
            val deniedBefore = getPreferences(MODE_PRIVATE).getBoolean("location_denied", false)
            if (deniedBefore && !shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION)) {
                finish("permanent")
                return
            }
            requestPermissions(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                requestId,
            )
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (receiptExportHandler?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        if (requestCode != requestId || pending == null) return
        if (grantResults.any { it == PackageManager.PERMISSION_GRANTED }) {
            getPreferences(MODE_PRIVATE).edit().remove("location_denied").apply()
            locate()
        } else {
            if (grantResults.isNotEmpty()) {
                getPreferences(MODE_PRIVATE).edit().putBoolean("location_denied", true).apply()
            }
            finish("denied")
        }
    }

    private fun locate() {
        // Validación efectiva justo antes de suscribirse: el permiso pudo
        // revocarse desde Ajustes mientras la solicitud estaba en curso.
        val precise = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        val coarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        if (!precise && !coarse) {
            finish("denied")
            return
        }
        val providers = try {
            locationManager.getProviders(true)
        } catch (_: Exception) {
            finish("unavailable")
            return
        }
        val supported = providers.filter {
            it == LocationManager.NETWORK_PROVIDER || (precise && it == LocationManager.GPS_PROVIDER)
        }
        if (supported.isEmpty()) {
            finish(if (providers.none { it == LocationManager.NETWORK_PROVIDER || it == LocationManager.GPS_PROVIDER }) "disabled" else "unavailable")
            return
        }
        val callback = LocationListener { position ->
            val result = pending ?: return@LocationListener
            stop()
            result.success(mapOf(
                "latitude" to position.latitude,
                "longitude" to position.longitude,
                "approximate" to (!precise || !position.hasAccuracy() || position.accuracy > 100f),
                "accuracy" to (if (position.hasAccuracy()) position.accuracy.toDouble() else null),
            ))
        }
        listener = callback
        var subscribed = false
        var revoked = false
        for (provider in supported) {
            try {
                locationManager.requestLocationUpdates(provider, 0L, 0f, callback, Looper.getMainLooper())
                subscribed = true
            } catch (_: SecurityException) {
                // Permiso revocado entre la validación y la suscripción.
                revoked = true
            } catch (_: Exception) {
                // A provider can disappear while resolving the location.
            }
        }
        when {
            revoked -> finish("denied")
            subscribed -> handler.postDelayed(timeout, 12000)
            else -> finish("unavailable")
        }
    }

    private fun finish(code: String) {
        val result = pending
        stop()
        result?.error(code, null, null)
    }

    private fun stop() {
        handler.removeCallbacks(timeout)
        listener?.let { locationManager.removeUpdates(it) }
        listener = null
        pending = null
    }

    override fun onStop() {
        if (listener != null) finish("cancelled")
        super.onStop()
    }

    override fun onDestroy() {
        mainScope.cancel()
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (nativePaymentHandler?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        finish("cancelled")
        locationChannel?.setMethodCallHandler(null)
        locationChannel = null
        checkoutChannel?.setMethodCallHandler(null)
        checkoutChannel = null
        googleAuthChannel?.setMethodCallHandler(null)
        googleAuthChannel = null
        nativePaymentHandler?.dispose()
        nativePaymentHandler = null
        receiptExportHandler?.dispose()
        receiptExportHandler = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
