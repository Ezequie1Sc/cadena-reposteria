package com.dulcegestion.mobile

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.http.SslError
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import java.io.ByteArrayInputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Vista aislada para el desafío 3DS 2.0 de Checkout API Orders.
 *
 * Contrato: `FLUTTER_V3.2.5_BACKEND_V3.6.5.md` («Transporte y origen en Android»).
 * - Recibe únicamente el HTML ya verificado por Flutter, sus encabezados de
 *   protección y el vencimiento. Nunca el Bearer, cookies de la app ni sesión.
 * - El documento principal se entrega mediante una navegación GET sintética de
 *   un solo uso interceptada en [WebViewClient.shouldInterceptRequest] con
 *   [WebResourceResponse] (estado 200, UTF-8 y encabezados originales). No usa
 *   `loadData`, `loadDataWithBaseURL` ni `loadHtmlString`.
 * - El origen sintético nunca sale a la red: cualquier otra petición a ese host
 *   recibe 404 local.
 * - Bloquea navegación principal posterior, ventanas emergentes, contenido
 *   mixto, acceso local, errores TLS, depuración y capturas (`FLAG_SECURE`).
 * - Cerrar, volver o vencer solo devuelve un resultado de consulta: la vista
 *   nunca acredita un pago.
 *
 * Mercado Pago no documenta un mecanismo Android/WebView para el desafío; esta
 * vista requiere homologación física antes de habilitarse (MOBILE_VALIDATED).
 */
class ThreeDsChallengeActivity : Activity() {

    private class Session(
        @Volatile var html: ByteArray?,
        val headers: Map<String, String>,
        val expiresAtMs: Long,
    )

    private val handler = Handler(Looper.getMainLooper())
    private var webView: WebView? = null
    private var session: Session? = null
    private var sessionPath: String = ""
    private var served = false
    private var finished = false
    private val expire = Runnable { complete(OUTCOME_EXPIRED) }
    private var backCallback: Any? = null

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        registerBack()
        val id = intent.getStringExtra(EXTRA_SESSION).orEmpty()
        val staged = sessions.remove(id)
        // Restauración tras muerte del proceso o recreación: nunca reutilizar
        // HTML. Flutter consulta de nuevo con el UUID original.
        if (savedInstanceState != null || staged == null || staged.html == null) {
            complete(OUTCOME_FAILED)
            return
        }
        val remaining = staged.expiresAtMs - System.currentTimeMillis()
        if (remaining <= 0) {
            staged.html = null
            complete(OUTCOME_EXPIRED)
            return
        }
        session = staged
        sessionPath = "/" + UUID.randomUUID().toString()

        val view = try {
            WebView(this)
        } catch (_: Exception) {
            // Sin proveedor WebView: la función permanece bloqueada.
            complete(OUTCOME_UNSUPPORTED)
            return
        }
        webView = view
        WebView.setWebContentsDebuggingEnabled(false)
        resetBrowsingState()
        view.settings.apply {
            // El iframe bancario requiere JavaScript. El documento principal
            // no contiene scripts y su CSP (default-src 'none') los bloquea.
            javaScriptEnabled = true
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            domStorageEnabled = false
            databaseEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            cacheMode = WebSettings.LOAD_NO_CACHE
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setGeolocationEnabled(false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                safeBrowsingEnabled = true
            }
        }
        CookieManager.getInstance().setAcceptCookie(true)
        // El iframe es de terceros respecto del origen sintético. Las cookies se
        // eliminan al abrir y al cerrar la vista (perfil efímero).
        CookieManager.getInstance().setAcceptThirdPartyCookies(view, true)
        view.webViewClient = IsolatedClient()

        setContentView(buildLayout(view))
        handler.postDelayed(expire, remaining)
        // removeAllCookies es asíncrono: el desafío se carga solo después de
        // confirmar el borrado, para que ninguna cookie previa (por ejemplo,
        // de un cierre interrumpido por muerte del proceso) llegue al iframe.
        CookieManager.getInstance().removeAllCookies {
            CookieManager.getInstance().flush()
            handler.post {
                if (!finished && webView === view) {
                    view.loadUrl("https://$SYNTHETIC_HOST$sessionPath")
                }
            }
        }
    }

    private fun buildLayout(view: WebView): LinearLayout {
        val density = resources.displayMetrics.density
        val pad = (16 * density).toInt()
        val bar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(BRAND_BURGUNDY)
            setPadding(pad, pad / 2, pad / 2, pad / 2)
        }
        val title = TextView(this).apply {
            setText(R.string.three_ds_title)
            setTextColor(Color.WHITE)
            textSize = 18f
            contentDescription = getString(R.string.three_ds_title_description)
        }
        val close = Button(this).apply {
            setText(R.string.three_ds_close)
            contentDescription = getString(R.string.three_ds_close_description)
            setOnClickListener { complete(OUTCOME_CLOSED) }
        }
        bar.addView(title, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        bar.addView(close)
        val hint = TextView(this).apply {
            setText(R.string.three_ds_hint)
            setPadding(pad, pad / 2, pad, pad / 2)
            textSize = 14f
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.WHITE)
            addView(bar, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(hint, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(view, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        }
    }

    private inner class IsolatedClient : WebViewClient() {
        override fun shouldInterceptRequest(
            view: WebView,
            request: WebResourceRequest,
        ): WebResourceResponse? {
            val url = request.url
            if (url.host != SYNTHETIC_HOST) return null
            val current = session
            val body = current?.html
            if (!served &&
                body != null &&
                request.isForMainFrame &&
                request.method.equals("GET", ignoreCase = true) &&
                url.scheme == "https" &&
                url.path == sessionPath &&
                url.query == null &&
                System.currentTimeMillis() < current.expiresAtMs
            ) {
                served = true
                current.html = null
                return WebResourceResponse(
                    "text/html",
                    "utf-8",
                    200,
                    "OK",
                    current.headers,
                    ByteArrayInputStream(body),
                )
            }
            // Recarga, recurso secundario o reutilización: nunca sale a la red.
            return WebResourceResponse(
                "text/plain",
                "utf-8",
                404,
                "Not Found",
                mapOf("Cache-Control" to "no-store"),
                ByteArrayInputStream(ByteArray(0)),
            )
        }

        override fun shouldOverrideUrlLoading(
            view: WebView,
            request: WebResourceRequest,
        ): Boolean {
            // Navegación principal posterior bloqueada; el iframe navega libre
            // dentro de su CSP (frame-src https://www.mercadopago.com.mx).
            return request.isForMainFrame
        }

        @SuppressLint("WebViewClientOnReceivedSslError")
        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
        }

        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError,
        ) {
            if (request.isForMainFrame) complete(OUTCOME_FAILED)
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            complete(OUTCOME_FAILED)
            return true
        }
    }

    /**
     * Android 13+ con retroceso predictivo no invoca [onBackPressed] para el
     * gesto: un callback explícito devuelve siempre «closed».
     */
    private fun registerBack() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val callback = OnBackInvokedCallback { complete(OUTCOME_CLOSED) }
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                callback,
            )
            backCallback = callback
        }
    }

    private fun unregisterBack() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            (backCallback as? OnBackInvokedCallback)?.let {
                onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it)
            }
        }
        backCallback = null
    }

    // Solo API < 33; en 33+ el gesto usa registerBack().
    @Deprecated("Deprecated in Java")
    @SuppressLint("GestureBackNavigation")
    override fun onBackPressed() {
        complete(OUTCOME_CLOSED)
    }

    private fun complete(outcome: String) {
        if (finished) return
        finished = true
        handler.removeCallbacks(expire)
        setResult(RESULT_OK, Intent().putExtra(RESULT_OUTCOME, outcome))
        teardown()
        finish()
    }

    private fun teardown() {
        session?.html = null
        session = null
        webView?.let { view ->
            view.stopLoading()
            view.webViewClient = WebViewClient()
            view.clearHistory()
            view.clearCache(true)
            view.clearFormData()
            (view.parent as? ViewGroup)?.removeView(view)
            view.removeAllViews()
            view.destroy()
        }
        webView = null
        resetBrowsingState()
    }

    private fun resetBrowsingState() {
        CookieManager.getInstance().removeAllCookies(null)
        CookieManager.getInstance().flush()
        WebStorage.getInstance().deleteAllData()
    }

    override fun onDestroy() {
        handler.removeCallbacks(expire)
        unregisterBack()
        if (!finished) {
            finished = true
            teardown()
        }
        super.onDestroy()
    }

    companion object {
        const val REQUEST_CODE = 7351
        const val EXTRA_SESSION = "three_ds_session"
        const val RESULT_OUTCOME = "three_ds_outcome"
        const val OUTCOME_CLOSED = "closed"
        const val OUTCOME_EXPIRED = "expired"
        const val OUTCOME_FAILED = "failed"
        const val OUTCOME_UNSUPPORTED = "unsupported"
        const val MAX_HTML_BYTES = 16 * 1024

        /**
         * Origen HTTPS sintético exclusivo, separado del backend y de toda
         * sesión web. `.invalid` (RFC 2606) nunca resuelve en DNS, por lo que
         * una falla de interceptación no puede salir a la red. Antes de la
         * homologación debe confirmarse con Mercado Pago que su página de
         * desafío admite este origen como contenedor del iframe.
         */
        const val SYNTHETIC_HOST = "3ds-challenge.dulcegestion.invalid"

        private const val BRAND_BURGUNDY = 0xFF6D0D1A.toInt()

        private val forwardedHeaders = setOf(
            "cache-control",
            "content-security-policy",
            "referrer-policy",
            "x-content-type-options",
            "x-3ds-expires-at",
        )

        private val sessions = ConcurrentHashMap<String, Session>()

        /**
         * Conserva el HTML solo en memoria y devuelve un identificador opaco.
         * El Intent nunca transporta el documento ni la URL bancaria.
         */
        fun stage(html: String, headers: Map<String, String>, expiresAtMs: Long): String? {
            val bytes = html.toByteArray(Charsets.UTF_8)
            if (bytes.isEmpty() || bytes.size > MAX_HTML_BYTES) return null
            if (expiresAtMs <= System.currentTimeMillis()) return null
            val filtered = headers.filterKeys { it.lowercase() in forwardedHeaders }
            if (filtered.keys.map { it.lowercase() }.toSet() != forwardedHeaders) return null
            val id = UUID.randomUUID().toString()
            sessions.clear()
            sessions[id] = Session(bytes, filtered, expiresAtMs)
            return id
        }

        fun discard(id: String) {
            sessions.remove(id)?.html = null
        }
    }
}
