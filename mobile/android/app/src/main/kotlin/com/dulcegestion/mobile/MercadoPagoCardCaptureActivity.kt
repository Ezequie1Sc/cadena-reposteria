package com.dulcegestion.mobile

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import com.mercadopago.sdk.android.coremethods.domain.utils.Result
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.cardnumber.CardNumberTextField
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.expirationdate.ExpirationDateTextField
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.pcitextfield.rememberPCIFieldState
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.securitycode.SecurityCodeTextField
import kotlinx.coroutines.launch

/**
 * Pantalla nativa Jetpack Compose que renderiza los campos seguros oficiales
 * `PCIFieldState` del SDK Mercado Pago Core Methods 1.0.4:
 * - `CardNumberTextField`
 * - `ExpirationDateTextField`
 * - `SecurityCodeTextField`
 *
 * Protegida con `FLAG_SECURE`. Nunca devuelve PAN ni CVV a Flutter; únicamente
 * entrega el `token` efímero generado por `coreMethods.generateCardToken`.
 */
class MercadoPagoCardCaptureActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (runCatching { window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) }.isFailure) {
            finishUnavailable()
            return
        }

        val publicKey = intent.getStringExtra(EXTRA_PUBLIC_KEY).orEmpty()
        val mode = intent.getStringExtra(EXTRA_MODE) ?: ""
        val amountLabel = intent.getStringExtra(EXTRA_AMOUNT_LABEL).orEmpty()
        val sdkCardId = intent.getStringExtra(EXTRA_SDK_CARD_ID).orEmpty()
        val lastFour = intent.getStringExtra(EXTRA_LAST_FOUR).orEmpty()

        if (savedInstanceState != null || BuildConfig.FLAVOR !in SANDBOX_FLAVORS ||
            window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE == 0 ||
            mode !in setOf(MODE_NEW_CARD_PAYMENT, MODE_ENROLL_CARD, MODE_SAVED_CARD_CVV) ||
            (mode == MODE_SAVED_CARD_CVV && sdkCardId.isBlank()) ||
            !runCatching { MercadoPagoSdkBridge.initialize(this, publicKey) }.getOrDefault(false)) {
            // El formulario no llegó a mostrarse: no es una cancelación del usuario.
            finishUnavailable()
            return
        }

        setContent {
            MaterialTheme {
                SecureCardCaptureScreen(
                    mode = mode,
                    amountLabel = amountLabel,
                    sdkCardId = sdkCardId,
                    lastFour = lastFour,
                    onCancel = {
                        setResult(Activity.RESULT_CANCELED)
                        finish()
                    },
                    onTokenGenerated = { token, brand, type ->
                        if (isFinishing || isDestroyed) return@SecureCardCaptureScreen
                        val data = Intent().apply {
                            putExtra(RESULT_TOKEN, token)
                            putExtra("type", type)
                            putExtra(RESULT_BRAND, brand)
                            putExtra(RESULT_MODE, mode)
                        }
                        setResult(Activity.RESULT_OK, data)
                        finish()
                    },
                )
            }
        }
    }

    private fun finishUnavailable() {
        setResult(Activity.RESULT_CANCELED, Intent().putExtra(RESULT_UNAVAILABLE, true))
        finish()
    }

    companion object {
        const val REQUEST_CODE = 3210
        const val RESULT_UNAVAILABLE = "capture_unavailable"
        const val EXTRA_PUBLIC_KEY = "public_key"
        const val EXTRA_MODE = "mode"
        const val EXTRA_AMOUNT_LABEL = "amount_label"
        const val EXTRA_SDK_CARD_ID = "sdk_card_id"
        const val EXTRA_LAST_FOUR = "last_four"

        const val MODE_NEW_CARD_PAYMENT = "new_card_payment"
        const val MODE_ENROLL_CARD = "enroll_card"
        const val MODE_SAVED_CARD_CVV = "saved_card_cvv"

        const val RESULT_TOKEN = "token"
        const val RESULT_BRAND = "brand"
        const val RESULT_MODE = "mode"
    }
}

private val Burgundy = Color(0xFF6D0D1A)
private val Cream = Color(0xFFF4E6D8)

@Composable
private fun SecureCardCaptureScreen(
    mode: String,
    amountLabel: String,
    sdkCardId: String,
    lastFour: String,
    onCancel: () -> Unit,
    onTokenGenerated: (token: String, brand: String, type: String) -> Unit,
) {
    val cardNumberState = rememberPCIFieldState()
    val expirationDateState = rememberPCIFieldState()
    val securityCodeState = rememberPCIFieldState()
    var cardholderName by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    val isSavedCardMode = mode == MercadoPagoCardCaptureActivity.MODE_SAVED_CARD_CVV
    val title = when (mode) {
        MercadoPagoCardCaptureActivity.MODE_ENROLL_CARD -> "Guardar tarjeta segura"
        MercadoPagoCardCaptureActivity.MODE_SAVED_CARD_CVV -> "Confirmar código de seguridad"
        else -> "Nueva tarjeta"
    }

    Scaffold(
        containerColor = Color.White,
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = title,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold,
                    color = Burgundy,
                )
                TextButton(onClick = onCancel, enabled = !busy) {
                    Text("Cancelar", color = Burgundy)
                }
            }

            Text("SANDBOX · Ambiente de pruebas. Utiliza únicamente tarjetas de prueba autorizadas por Mercado Pago.", color = Burgundy)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(Burgundy, RoundedCornerShape(18.dp))
                    .padding(20.dp),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = "DulceGestión",
                        color = Color.White,
                        fontWeight = FontWeight.Bold,
                        fontSize = 18.sp,
                    )
                    Text(
                        text = if (isSavedCardMode && lastFour.isNotEmpty()) {
                            "•••• •••• •••• $lastFour"
                        } else {
                            "•••• •••• •••• ••••"
                        },
                        color = Color.White,
                        fontSize = 18.sp,
                        letterSpacing = 2.sp,
                    )
                    Text(
                        text = "Campos PCI seguros · Mercado Pago Core Methods",
                        color = Cream.copy(alpha = 0.85f),
                        fontSize = 12.sp,
                    )
                }
            }

            if (!isSavedCardMode) {
                Text("Número de tarjeta", fontWeight = FontWeight.Medium, fontSize = 14.sp)
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .border(1.dp, Color(0xFFD5C8C8), RoundedCornerShape(12.dp))
                        .padding(horizontal = 14.dp, vertical = 14.dp),
                ) {
                    CardNumberTextField(
                        state = cardNumberState,
                        onEvent = {},
                        modifier = Modifier.fillMaxWidth(),
                    )
                }

                OutlinedTextField(
                    value = cardholderName,
                    onValueChange = { cardholderName = it },
                    label = { Text("Titular de la tarjeta") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(12.dp),
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (!isSavedCardMode) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("Vencimiento", fontWeight = FontWeight.Medium, fontSize = 14.sp)
                        Spacer(modifier = Modifier.height(6.dp))
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .border(1.dp, Color(0xFFD5C8C8), RoundedCornerShape(12.dp))
                                .padding(horizontal = 14.dp, vertical = 14.dp),
                        ) {
                            ExpirationDateTextField(
                                state = expirationDateState,
                                onEvent = {},
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                }
                Column(modifier = Modifier.weight(1f)) {
                    Text("CVV", fontWeight = FontWeight.Medium, fontSize = 14.sp)
                    Spacer(modifier = Modifier.height(6.dp))
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .border(1.dp, Color(0xFFD5C8C8), RoundedCornerShape(12.dp))
                            .padding(horizontal = 14.dp, vertical = 14.dp),
                    ) {
                        SecurityCodeTextField(
                            state = securityCodeState,
                            onEvent = {},
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }

            if (errorMessage != null) {
                Text(
                    text = errorMessage!!,
                    color = Color(0xFFB3261E),
                    fontSize = 13.sp,
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            Button(
                onClick = {
                    if (busy) return@Button
                    busy = true
                    errorMessage = null
                    scope.launch {
                        try {
                            val tokenResult = if (isSavedCardMode) {
                                MercadoPagoSdkBridge.generateSavedCardToken(
                                    sdkCardId = sdkCardId,
                                    securityCodeState = securityCodeState,
                                    cardholderName = cardholderName,
                                )
                            } else {
                                MercadoPagoSdkBridge.generateNewCardToken(
                                    cardNumberState = cardNumberState,
                                    expirationDateState = expirationDateState,
                                    securityCodeState = securityCodeState,
                                    cardholderName = cardholderName,
                                )
                            }
                            if (tokenResult is Result.Success) {
                                val method = MercadoPagoSdkBridge.methodFor(tokenResult.data)
                                if (method == null) {
                                    errorMessage = "No se pudo verificar la marca y el tipo de tarjeta."
                                } else {
                                    onTokenGenerated(tokenResult.data.token, method.first, method.second)
                                }
                            } else {
                                errorMessage = "Revisa los datos de la tarjeta."
                            }
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            errorMessage = "No pudimos verificar la tarjeta."
                        } finally {
                            busy = false
                        }
                    }
                },
                enabled = !busy,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp),
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(containerColor = Burgundy),
            ) {
                if (busy) {
                    CircularProgressIndicator(
                        color = Color.White,
                        strokeWidth = 2.dp,
                        modifier = Modifier.height(20.dp),
                    )
                } else {
                    Text(
                        text = if (amountLabel.isNotEmpty() && !isSavedCardMode) {
                            "Pagar $amountLabel"
                        } else if (isSavedCardMode) {
                            "Confirmar pago $amountLabel".trim()
                        } else {
                            "Guardar tarjeta"
                        },
                        color = Color.White,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
        }
    }
}
