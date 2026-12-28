package com.dulcegestion.mobile

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import com.mercadopago.sdk.android.coremethods.domain.utils.Result
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.cardnumber.CardNumberTextField
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.cardnumber.CardNumberTextFieldEvent
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.expirationdate.ExpirationDateTextField
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.expirationdate.ExpirationDateTextFieldEvent
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.pcitextfield.rememberPCIFieldState
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.securitycode.SecurityCodeTextField
import com.mercadopago.sdk.android.coremethods.ui.components.textfield.securitycode.SecurityCodeTextFieldEvent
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
 *
 * La tarjeta interactiva solo refleja lo que el SDK publica por eventos: BIN
 * (primeros dígitos, no sensible), últimos cuatro, longitudes y foco. El resto
 * del número, el vencimiento y el CVV se muestran enmascarados.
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
        // Solo un pago con tarjeta nueva puede ofrecer guardarla, y solo si
        // Flutter confirmó la capacidad `tarjetas_guardadas` del backend.
        val offerSave = mode == MODE_NEW_CARD_PAYMENT && intent.getBooleanExtra(EXTRA_OFFER_SAVE, false)

        if (savedInstanceState != null || BuildConfig.FLAVOR !in SANDBOX_FLAVORS ||
            window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE == 0 ||
            mode !in setOf(MODE_NEW_CARD_PAYMENT, MODE_ENROLL_CARD, MODE_SAVED_CARD_CVV) ||
            (mode == MODE_SAVED_CARD_CVV && sdkCardId.isBlank()) ||
            !runCatching { MercadoPagoSdkBridge.initialize(this, publicKey) }.getOrDefault(false)) {
            // El formulario no llegó a mostrarse: no es una cancelación del usuario.
            finishUnavailable()
            return
        }

        val reduceMotion = runCatching {
            Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        }.getOrDefault(false)

        setContent {
            MaterialTheme {
                SecureCardCaptureScreen(
                    mode = mode,
                    amountLabel = amountLabel,
                    sdkCardId = sdkCardId,
                    lastFour = lastFour,
                    offerSave = offerSave,
                    reduceMotion = reduceMotion,
                    onCancel = {
                        setResult(Activity.RESULT_CANCELED)
                        finish()
                    },
                    onTokenGenerated = { token, brand, type, saveToken ->
                        if (isFinishing || isDestroyed) return@SecureCardCaptureScreen
                        val data = Intent().apply {
                            putExtra(RESULT_TOKEN, token)
                            putExtra("type", type)
                            putExtra(RESULT_BRAND, brand)
                            putExtra(RESULT_MODE, mode)
                            if (saveToken != null) putExtra(RESULT_SAVE_TOKEN, saveToken)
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
        const val EXTRA_OFFER_SAVE = "offer_save"

        const val MODE_NEW_CARD_PAYMENT = "new_card_payment"
        const val MODE_ENROLL_CARD = "enroll_card"
        const val MODE_SAVED_CARD_CVV = "saved_card_cvv"

        const val RESULT_TOKEN = "token"
        const val RESULT_SAVE_TOKEN = "save_token"
        const val RESULT_BRAND = "brand"
        const val RESULT_MODE = "mode"
    }
}

private val Burgundy = Color(0xFF6D0D1A)
private val BurgundyLight = Color(0xFF8E1A2C)
private val BurgundyDeep = Color(0xFF4A0811)
private val Cream = Color(0xFFFAF6EF)
private val Ink = Color(0xFF2B1A1C)
private val Muted = Color(0xFF8A7A7C)
private val Line = Color(0xFFE6DCD3)
private val Success = Color(0xFF37845A)
private val ErrorRed = Color(0xFFB3261E)
private val Gold = Color(0xFFD9B26B)

private enum class DisplayBrand { VISA, MASTER, UNKNOWN }

/** Marca solo para presentación: el token y `methodFor` deciden la marca real. */
private fun brandFromBin(bin: String): DisplayBrand {
    if (bin.startsWith("4")) return DisplayBrand.VISA
    val two = bin.take(2).toIntOrNull() ?: return DisplayBrand.UNKNOWN
    val four = bin.take(4).toIntOrNull() ?: 0
    return if (two in 51..55 || four in 2221..2720) DisplayBrand.MASTER else DisplayBrand.UNKNOWN
}

/**
 * Número de 16 posiciones en grupos de cuatro. El SDK solo publica la longitud
 * en cada tecla, el BIN (primeros 8 dígitos, al alcanzar 8) y los últimos
 * cuatro: esos se muestran; cada otro dígito capturado aparece como `•`
 * resaltado y las posiciones pendientes como `0` atenuado.
 */
private fun maskedNumber(bin: String, length: Int, lastFour: String, savedLastFour: String): List<Pair<Char, Boolean>> {
    if (savedLastFour.isNotEmpty()) {
        return List(16) { i -> if (i >= 12) savedLastFour.getOrElse(i - 12) { '•' } to true else '•' to true }
    }
    return List(16) { i ->
        val typed = i < length
        val char = when {
            typed && i < bin.length && i < 8 -> bin[i]
            typed && lastFour.length == 4 && i >= 12 && length >= 16 -> lastFour[i - 12]
            typed -> '•'
            else -> '0'
        }
        char to typed
    }
}

@Composable
private fun SecureCardCaptureScreen(
    mode: String,
    amountLabel: String,
    sdkCardId: String,
    lastFour: String,
    offerSave: Boolean,
    reduceMotion: Boolean,
    onCancel: () -> Unit,
    onTokenGenerated: (token: String, brand: String, type: String, saveToken: String?) -> Unit,
) {
    val cardNumberState = rememberPCIFieldState()
    val expirationDateState = rememberPCIFieldState()
    val securityCodeState = rememberPCIFieldState()
    var cardholderName by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var errorMessage by remember { mutableStateOf<String?>(null) }
    var saveCard by remember { mutableStateOf(false) }

    var bin by remember { mutableStateOf("") }
    var numberLength by remember { mutableIntStateOf(0) }
    var typedLastFour by remember { mutableStateOf("") }
    var numberValid by remember { mutableStateOf(false) }
    var numberFocused by remember { mutableStateOf(false) }
    var expiryLength by remember { mutableIntStateOf(0) }
    var expiryValid by remember { mutableStateOf(false) }
    var expiryFocused by remember { mutableStateOf(false) }
    var cvvLength by remember { mutableIntStateOf(0) }
    var cvvValid by remember { mutableStateOf(false) }
    var cvvFocused by remember { mutableStateOf(false) }
    var nameFocused by remember { mutableStateOf(false) }
    var manualFlip by remember { mutableStateOf<Boolean?>(null) }
    var attempted by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    val isSavedCardMode = mode == MercadoPagoCardCaptureActivity.MODE_SAVED_CARD_CVV
    val isEnroll = mode == MercadoPagoCardCaptureActivity.MODE_ENROLL_CARD
    val title = when (mode) {
        MercadoPagoCardCaptureActivity.MODE_SAVED_CARD_CVV -> "Código de seguridad"
        else -> "Nueva tarjeta"
    }
    val brand = brandFromBin(bin)
    // El reverso se muestra al enfocar el CVV; el usuario también puede voltearla.
    val flipped = manualFlip ?: cvvFocused
    val rotation by animateFloatAsState(
        targetValue = if (flipped) 180f else 0f,
        animationSpec = if (reduceMotion) tween(0) else tween(600, easing = FastOutSlowInEasing),
        label = "card-flip",
    )
    val formValid = if (isSavedCardMode) {
        cvvValid
    } else {
        numberValid && expiryValid && cvvValid && cardholderName.trim().length >= 3
    }

    BackHandler(enabled = !busy) { onCancel() }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Cream)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .clickable(enabled = !busy, onClick = onCancel)
                    .semantics { contentDescription = "Volver" },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(modifier = Modifier.size(18.dp)) {
                    val w = size.width
                    val stroke = 2.2.dp.toPx()
                    drawLine(Burgundy, Offset(w * 0.9f, w / 2), Offset(w * 0.1f, w / 2), stroke, StrokeCap.Round)
                    drawLine(Burgundy, Offset(w * 0.1f, w / 2), Offset(w * 0.45f, w * 0.15f), stroke, StrokeCap.Round)
                    drawLine(Burgundy, Offset(w * 0.1f, w / 2), Offset(w * 0.45f, w * 0.85f), stroke, StrokeCap.Round)
                }
            }
            Text(text = title, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Ink)
            Spacer(Modifier.weight(1f))
            SandboxPill()
        }

        CardPreview(
            rotation = rotation,
            brand = brand,
            number = maskedNumber(bin, numberLength, typedLastFour, if (isSavedCardMode) lastFour else ""),
            holder = cardholderName,
            expiryLength = if (isSavedCardMode) 4 else expiryLength,
            cvvLength = cvvLength,
            savedMode = isSavedCardMode,
        )

        Row(
            modifier = Modifier
                .align(Alignment.CenterHorizontally)
                .clip(RoundedCornerShape(12.dp))
                .clickable { manualFlip = !flipped }
                .padding(horizontal = 10.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Canvas(modifier = Modifier.size(13.dp)) {
                drawArc(
                    color = Burgundy,
                    startAngle = -60f,
                    sweepAngle = 300f,
                    useCenter = false,
                    style = Stroke(width = 1.6.dp.toPx(), cap = StrokeCap.Round),
                )
            }
            Spacer(Modifier.width(6.dp))
            Text("Voltear tarjeta", color = Burgundy, fontSize = 13.sp, fontWeight = FontWeight.Medium)
        }

        if (!isSavedCardMode) {
            FieldLabel("Número de tarjeta")
            FieldShell(focused = numberFocused, valid = numberValid, error = attempted && !numberValid) {
                CardNumberTextField(
                    state = cardNumberState,
                    onEvent = { event ->
                        when (event) {
                            is CardNumberTextFieldEvent.OnBinChanged -> bin = event.cardBin.orEmpty()
                            is CardNumberTextFieldEvent.OnLastFourDigitsFilled -> typedLastFour = event.lastFourDigits.orEmpty()
                            is CardNumberTextFieldEvent.OnLengthChanged -> {
                                numberLength = event.length
                                if (event.length < 8) bin = ""
                                if (event.length < 16) typedLastFour = ""
                            }
                            is CardNumberTextFieldEvent.IsValid -> numberValid = event.isValid
                            is CardNumberTextFieldEvent.OnFocusChanged -> {
                                numberFocused = event.isFocused
                                if (event.isFocused) manualFlip = null
                            }
                            else -> Unit
                        }
                    },
                    modifier = Modifier.fillMaxWidth(),
                )
            }

            FieldLabel("Nombre del titular")
            FieldShell(focused = nameFocused, valid = cardholderName.trim().length >= 3, error = attempted && cardholderName.trim().length < 3, padded = false) {
                TextField(
                    value = cardholderName,
                    onValueChange = { value ->
                        cardholderName = value.filter { it.isLetter() || it == ' ' || it == '.' || it == '\'' }.take(40)
                    },
                    placeholder = { Text("Nombre completo", color = Muted) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = Color.Transparent,
                        unfocusedContainerColor = Color.Transparent,
                        disabledContainerColor = Color.Transparent,
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                        cursorColor = Burgundy,
                    ),
                    modifier = Modifier
                        .fillMaxWidth()
                        .onFocusChanged {
                            nameFocused = it.isFocused
                            if (it.isFocused) manualFlip = null
                        },
                )
            }
        }

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (!isSavedCardMode) {
                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    FieldLabel("Vencimiento")
                    FieldShell(focused = expiryFocused, valid = expiryValid, error = attempted && !expiryValid) {
                        ExpirationDateTextField(
                            state = expirationDateState,
                            onEvent = { event ->
                                when (event) {
                                    is ExpirationDateTextFieldEvent.OnLengthChanged -> expiryLength = event.length
                                    is ExpirationDateTextFieldEvent.IsValid -> expiryValid = event.isValid
                                    is ExpirationDateTextFieldEvent.OnFocusChanged -> {
                                        expiryFocused = event.isFocused
                                        if (event.isFocused) manualFlip = null
                                    }
                                    else -> Unit
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                FieldLabel("CVV")
                FieldShell(focused = cvvFocused, valid = cvvValid, error = attempted && !cvvValid) {
                    SecurityCodeTextField(
                        state = securityCodeState,
                        onEvent = { event ->
                            when (event) {
                                is SecurityCodeTextFieldEvent.OnLengthChanged -> cvvLength = event.length
                                is SecurityCodeTextFieldEvent.IsValid -> cvvValid = event.isValid
                                is SecurityCodeTextFieldEvent.OnFocusChanged -> {
                                    cvvFocused = event.isFocused
                                    if (event.isFocused) manualFlip = null
                                }
                                else -> Unit
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
        }

        if (offerSave) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .clickable(enabled = !busy) { saveCard = !saveCard },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(
                    checked = saveCard,
                    onCheckedChange = { saveCard = it },
                    enabled = !busy,
                    colors = CheckboxDefaults.colors(checkedColor = Burgundy, uncheckedColor = Muted),
                )
                Text("Guardar tarjeta para futuras compras", color = Ink, fontSize = 14.sp)
            }
        }

        if (errorMessage != null) {
            Text(text = errorMessage!!, color = ErrorRed, fontSize = 13.sp)
        }

        Spacer(modifier = Modifier.height(4.dp))

        val buttonColor by animateColorAsState(
            targetValue = if (busy) Color(0xFFB87B85) else Burgundy,
            animationSpec = tween(if (reduceMotion) 0 else 250),
            label = "pay-color",
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(56.dp)
                .shadow(if (busy) 0.dp else 6.dp, RoundedCornerShape(28.dp), ambientColor = Burgundy, spotColor = Burgundy)
                .clip(RoundedCornerShape(28.dp))
                .background(buttonColor)
                .clickable(enabled = !busy) {
                    if (!formValid) {
                        attempted = true
                        errorMessage = "Revisa los datos marcados de la tarjeta."
                        return@clickable
                    }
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
                                    // Los tokens son de un solo uso: guardar la tarjeta
                                    // requiere un segundo token independiente del pago.
                                    var saveToken: String? = null
                                    if (offerSave && saveCard) {
                                        val second = MercadoPagoSdkBridge.generateNewCardToken(
                                            cardNumberState = cardNumberState,
                                            expirationDateState = expirationDateState,
                                            securityCodeState = securityCodeState,
                                            cardholderName = cardholderName,
                                        )
                                        if (second is Result.Success) saveToken = second.data.token
                                    }
                                    onTokenGenerated(tokenResult.data.token, method.first, method.second, saveToken)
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
                }
                .semantics {
                    contentDescription = if (busy) "Verificando tarjeta" else ""
                },
            contentAlignment = Alignment.Center,
        ) {
            if (busy) {
                WormDots(reduceMotion)
            } else {
                Text(
                    text = when {
                        isSavedCardMode -> "Confirmar pago $amountLabel".trim()
                        isEnroll -> "Guardar tarjeta"
                        amountLabel.isNotEmpty() -> "Pagar $amountLabel"
                        else -> "Continuar al pago"
                    },
                    color = Color.White,
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 16.sp,
                )
            }
        }

        Row(
            modifier = Modifier.align(Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Canvas(modifier = Modifier.size(13.dp)) {
                val w = size.width
                val stroke = 1.5.dp.toPx()
                drawRoundRect(Success, Offset(w * 0.15f, w * 0.05f), Size(w * 0.7f, w * 0.85f), CornerRadius(w * 0.3f), style = Stroke(stroke))
                drawLine(Success, Offset(w * 0.33f, w * 0.48f), Offset(w * 0.47f, w * 0.62f), stroke, StrokeCap.Round)
                drawLine(Success, Offset(w * 0.47f, w * 0.62f), Offset(w * 0.68f, w * 0.38f), stroke, StrokeCap.Round)
            }
            Spacer(Modifier.width(6.dp))
            Text(
                text = if (isEnroll) "Registro seguro con Mercado Pago" else "Pago seguro con Mercado Pago",
                color = Success,
                fontSize = 12.sp,
            )
        }
    }
}

@Composable
private fun SandboxPill() {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(Color(0xFFF3E6C9))
            .padding(horizontal = 10.dp, vertical = 4.dp)
            .semantics { contentDescription = "Sandbox. Usa solo tarjetas de prueba, sin cobros reales." },
    ) {
        Text("Sandbox · Prueba", color = Color(0xFF7A5512), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun FieldLabel(text: String) {
    Text(text, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.Medium)
}

@Composable
private fun FieldShell(
    focused: Boolean,
    valid: Boolean,
    error: Boolean,
    padded: Boolean = true,
    content: @Composable () -> Unit,
) {
    val border by animateColorAsState(
        targetValue = when {
            error -> ErrorRed
            focused -> Burgundy
            valid -> Success
            else -> Line
        },
        animationSpec = tween(180),
        label = "field-border",
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .border(if (focused) 1.6.dp else 1.dp, border, RoundedCornerShape(16.dp))
            .padding(horizontal = if (padded) 16.dp else 0.dp, vertical = if (padded) 16.dp else 0.dp),
    ) {
        content()
    }
}

@Composable
private fun CardPreview(
    rotation: Float,
    brand: DisplayBrand,
    number: List<Pair<Char, Boolean>>,
    holder: String,
    expiryLength: Int,
    cvvLength: Int,
    savedMode: Boolean,
) {
    val density = LocalDensity.current.density
    val shape = RoundedCornerShape(20.dp)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .aspectRatio(1.586f)
            .graphicsLayer {
                rotationY = rotation
                cameraDistance = 14f * density
            }
            .shadow(14.dp, shape, ambientColor = BurgundyDeep, spotColor = BurgundyDeep)
            .clip(shape)
            .background(Brush.linearGradient(listOf(BurgundyLight, Burgundy, BurgundyDeep))),
    ) {
        if (rotation <= 90f) {
            CardFront(brand, number, holder, expiryLength, savedMode)
        } else {
            Box(modifier = Modifier.fillMaxSize().graphicsLayer { rotationY = 180f }) {
                CardBack(cvvLength)
            }
        }
    }
}

@Composable
private fun CardFront(
    brand: DisplayBrand,
    number: List<Pair<Char, Boolean>>,
    holder: String,
    expiryLength: Int,
    savedMode: Boolean,
) {
    Column(modifier = Modifier.fillMaxSize().padding(20.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Canvas(modifier = Modifier.width(42.dp).height(31.dp)) {
                val w = size.width
                val h = size.height
                drawRoundRect(
                    brush = Brush.linearGradient(listOf(Color(0xFFF1D592), Gold, Color(0xFFB88A3E))),
                    cornerRadius = CornerRadius(6.dp.toPx()),
                )
                val line = Color(0xFF9C7433).copy(alpha = 0.6f)
                val s = 1.dp.toPx()
                drawLine(line, Offset(0f, h / 3), Offset(w, h / 3), s)
                drawLine(line, Offset(0f, h * 2 / 3), Offset(w, h * 2 / 3), s)
                drawLine(line, Offset(w / 3, 0f), Offset(w / 3, h), s)
                drawLine(line, Offset(w * 2 / 3, 0f), Offset(w * 2 / 3, h), s)
            }
            Spacer(Modifier.weight(1f))
            BrandMark(brand)
        }
        Spacer(Modifier.weight(1f))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            number.chunked(4).forEach { group ->
                Row {
                    group.forEach { (char, typed) ->
                        Text(
                            text = char.toString(),
                            color = Color.White.copy(alpha = if (typed) 1f else 0.32f),
                            fontSize = 19.sp,
                            fontWeight = FontWeight.SemiBold,
                            letterSpacing = 1.sp,
                        )
                    }
                }
            }
        }
        Spacer(Modifier.weight(1f))
        Row(verticalAlignment = Alignment.Bottom) {
            Column(modifier = Modifier.weight(1f)) {
                Text("TITULAR", color = Color.White.copy(alpha = 0.7f), fontSize = 10.sp, letterSpacing = 1.sp)
                Text(
                    text = if (savedMode) "TARJETA GUARDADA" else holder.trim().uppercase().ifEmpty { "NOMBRE DEL TITULAR" },
                    color = Color.White.copy(alpha = if (holder.isBlank() && !savedMode) 0.75f else 1f),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("VENCE", color = Color.White.copy(alpha = 0.7f), fontSize = 10.sp, letterSpacing = 1.sp)
                val mask = "MM/AA".toCharArray()
                // El SDK no expone el vencimiento: cada dígito capturado se enmascara.
                var digits = 0
                for (i in mask.indices) {
                    if (mask[i] == '/') continue
                    if (digits < expiryLength) mask[i] = '•'
                    digits++
                }
                Text(String(mask), color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun BrandMark(brand: DisplayBrand) {
    when (brand) {
        DisplayBrand.VISA -> Text(
            "VISA",
            color = Color.White,
            fontSize = 22.sp,
            fontWeight = FontWeight.ExtraBold,
            fontStyle = FontStyle.Italic,
            letterSpacing = 1.sp,
        )
        DisplayBrand.MASTER -> Canvas(
            modifier = Modifier
                .width(46.dp)
                .height(28.dp)
                .semantics { contentDescription = "Mastercard" },
        ) {
            val r = size.height / 2
            drawCircle(Color(0xFFEB001B), r, Offset(r, r))
            drawCircle(Color(0xFFF79E1B).copy(alpha = 0.9f), r, Offset(size.width - r, r))
        }
        DisplayBrand.UNKNOWN -> Text(
            "DulceGestión",
            color = Color.White,
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold,
            fontStyle = FontStyle.Italic,
        )
    }
}

@Composable
private fun CardBack(cvvLength: Int) {
    Column(modifier = Modifier.fillMaxSize().padding(vertical = 20.dp)) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(40.dp)
                .background(Color(0xFF2A0509)),
        )
        Spacer(Modifier.height(18.dp))
        Row(
            modifier = Modifier.padding(horizontal = 20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(36.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(Color(0xFFF2E9E4)),
            )
            Spacer(Modifier.width(8.dp))
            Box(
                modifier = Modifier
                    .width(64.dp)
                    .height(36.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(Color.White),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = if (cvvLength == 0) "CVV" else "•".repeat(cvvLength.coerceAtMost(4)),
                    color = if (cvvLength == 0) Muted else Ink,
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    letterSpacing = 2.sp,
                )
            }
        }
        Spacer(Modifier.weight(1f))
        Text(
            "Código de seguridad",
            color = Color.White,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(horizontal = 20.dp),
        )
    }
}

/** Dos puntos blancos que se persiguen y estiran (efecto gusano). */
@Composable
private fun WormDots(reduceMotion: Boolean) {
    val transition = rememberInfiniteTransition(label = "worm")
    val t by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(900, easing = LinearEasing), RepeatMode.Reverse),
        label = "worm-t",
    )
    Canvas(modifier = Modifier.width(40.dp).height(10.dp)) {
        val r = size.height / 2
        val travel = size.width - size.height
        val p = if (reduceMotion) 0.5f else t
        val lead = FastOutSlowInEasing.transform(p)
        val tail = FastOutSlowInEasing.transform((p - 0.18f).coerceIn(0f, 1f) / 0.82f)
        val a = r + travel * minOf(lead, tail)
        val b = r + travel * maxOf(lead, tail)
        drawLine(Color.White.copy(alpha = 0.55f), Offset(a, r), Offset(b, r), size.height * 0.55f, StrokeCap.Round)
        drawCircle(Color.White, r, Offset(r + travel * lead, r))
        drawCircle(Color.White, r, Offset(r + travel * tail, r))
    }
}
