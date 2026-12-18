package com.dulcegestion.mobile

import android.content.Context
import com.mercadopago.sdk.android.coremethods.domain.interactor.coreMethods
import com.mercadopago.sdk.android.coremethods.domain.model.BuyerIdentification
import com.mercadopago.sdk.android.coremethods.domain.model.CardToken
import com.mercadopago.sdk.android.coremethods.domain.model.ResultError
import com.mercadopago.sdk.android.coremethods.domain.utils.Result
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.pcitextfield.PCIFieldState
import com.mercadopago.sdk.android.domain.model.CountryCode
import com.mercadopago.sdk.android.initializer.MercadoPagoSDK

/**
 * Integración real con el SDK oficial Mercado Pago Android (`sdk-android-bom:1.0.4`,
 * módulo `core-methods`).
 *
 * - Inicializa `MercadoPagoSDK` únicamente con la `public_key` autorizada por
 *   `GET /movil/pagos/capacidades` del backend FastAPI V3.6.0.
 * - Tokeniza exclusivamente mediante `PCIFieldState` (sin exponer PAN ni CVV).
 * - Distingue tokenización de tarjeta nueva, registro independiente de tarjeta y
 *   tokenización de CVV para tarjeta guardada (`cardId`).
 */
object MercadoPagoSdkBridge {

    /**
     * Deja el SDK configurado con la `public_key` vigente del backend.
     *
     * El SDK es un singleton de proceso. Antes, una segunda llamada con otra
     * clave (rotación de credenciales en el servidor con la app abierta)
     * devolvía `false` y la captura se cerraba sin mostrar el formulario.
     * Ahora se aplica la configuración nueva con `setNewConfiguration`, la API
     * oficial del SDK para cambiar de clave sin reiniciar el proceso.
     */
    @Synchronized
    fun initialize(context: Context, publicKey: String): Boolean {
        val cleanKey = publicKey.trim()
        if (cleanKey.isEmpty()) return false
        if (!MercadoPagoSDK.isInitialized) {
            MercadoPagoSDK.initialize(
                context = context.applicationContext,
                publicKey = cleanKey,
                countryCode = CountryCode.MEX,
            )
        } else if (MercadoPagoSDK.publicKey != cleanKey ||
            MercadoPagoSDK.countryCode != CountryCode.MEX) {
            MercadoPagoSDK.setNewConfiguration(cleanKey, CountryCode.MEX)
        }
        return MercadoPagoSDK.isInitialized && MercadoPagoSDK.publicKey == cleanKey
    }

    suspend fun methodFor(token: CardToken): Pair<String, String>? {
        val bin = token.firstSixDigits ?: return null
        if (bin.length != 6 || !bin.all { it.isDigit() } || token.liveMode == true) return null
        val result = MercadoPagoSDK.getInstance().coreMethods.getPaymentMethods(bin)
        if (result !is Result.Success) return null
        val method = result.data.singleOrNull() ?: return null
        val brand = method.id ?: return null
        val type = method.paymentTypeId ?: return null
        if (brand !in setOf("visa", "master") || type !in setOf("credit_card", "debit_card")) return null
        return brand to type
    }

    fun isInitialized(): Boolean = MercadoPagoSDK.isInitialized

    /**
     * Genera un token efímero de un solo uso para pago con tarjeta nueva o para
     * registro independiente en cartera (`POST /movil/cartera/tarjetas`).
     */
    suspend fun generateNewCardToken(
        cardNumberState: PCIFieldState,
        expirationDateState: PCIFieldState,
        securityCodeState: PCIFieldState,
        cardholderName: String,
    ): Result<CardToken, ResultError> {
        val coreMethods = MercadoPagoSDK.getInstance().coreMethods
        return coreMethods.generateCardToken(
            cardNumberState = cardNumberState,
            expirationDateState = expirationDateState,
            securityCodeState = securityCodeState,
            buyerIdentification = BuyerIdentification(
                name = cardholderName.trim(),
            ),
        )
    }

    /**
     * Genera un token efímero nuevo para pagar con una tarjeta previamente guardada
     * (`SavedCard.tarjeta_sdk`) solicitando únicamente el CVV en campo seguro PCI.
     */
    suspend fun generateSavedCardToken(
        sdkCardId: String,
        securityCodeState: PCIFieldState,
        cardholderName: String = "",
    ): Result<CardToken, ResultError> {
        val coreMethods = MercadoPagoSDK.getInstance().coreMethods
        return coreMethods.generateCardToken(
            cardId = sdkCardId.trim(),
            securityCodeState = securityCodeState,
            buyerIdentification = BuyerIdentification(
                name = cardholderName.trim(),
            ),
        )
    }
}
