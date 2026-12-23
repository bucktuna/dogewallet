package app.dogewallet

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.PackageManager
import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.dogewallet.core.Amount
import app.dogewallet.core.BackupQuiz
import app.dogewallet.core.BalanceFreshness
import app.dogewallet.core.DogecoinAddress
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.RevealSession
import app.dogewallet.core.RevealSessionMachine
import app.dogewallet.core.SavedAddressBook
import app.dogewallet.core.SendPreview
import com.google.common.util.concurrent.ListenableFuture
import java.util.concurrent.Executors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val Paper = Color(0xFFF8F4EC)
private val Ink = Color(0xFF1A1612)
private val Muted = Color(0xFF7A7268)

private object PrivacyNotice {
    const val SINGLE_ADDRESS =
        "Dogewallet currently uses a single static address for receives and change. Anyone you share this address with, and the configured explorer API, can see this wallet's full balance, transaction history, and request IP. Treat it like a small spending wallet and avoid storing large balances here."
}
private val Gold = Color(0xFFC2A633)
private val Card = Color.White
private val Danger = Color(0xFFB42318)
private val Testnet = Color(0xFFC4731C)

@Composable
fun DogewalletTheme(content: @Composable () -> Unit) {
    MaterialTheme(content = content)
}

@Composable
fun DogewalletRoot(
    viewModel: WalletViewModel,
    authenticate: (title: String, subtitle: String, onSuccess: () -> Unit, onFailure: (String) -> Unit) -> Unit,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    Box(Modifier.fillMaxSize().background(Paper)) {
        when {
            state.hasWallet && state.locked -> LockScreen(state, viewModel, authenticate)
            state.hasWallet -> HomeScreen(state, viewModel, authenticate)
            else -> OnboardingScreen(state, viewModel)
        }
    }
}

@Composable
private fun LockScreen(
    state: WalletUiState,
    viewModel: WalletViewModel,
    authenticate: (title: String, subtitle: String, onSuccess: () -> Unit, onFailure: (String) -> Unit) -> Unit,
) {
    fun promptUnlock() {
        authenticate(
            "Unlock Dogewallet",
            "Confirm it is you before opening this wallet.",
            { viewModel.unlockAfterAuth() },
            { message -> viewModel.noteAuthFailure(message) },
        )
    }
    LaunchedEffect(Unit) { promptUnlock() }
    Column(
        Modifier.fillMaxSize().safeDrawingPadding().padding(28.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Spacer(Modifier.height(24.dp))
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Dogewallet", fontSize = 36.sp, fontWeight = FontWeight.SemiBold, color = Ink)
            Text("Unlock to view this wallet.", color = Muted)
            state.error?.let { Text(it, color = Danger) }
        }
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Button(
                onClick = { promptUnlock() },
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = Ink),
            ) { Text("Unlock Dogewallet") }
            if (state.storageCorrupted) {
                Button(
                    onClick = {
                        authenticate(
                            "Wipe corrupted wallet",
                            "Confirm it is you before wiping the unreadable wallet store.",
                            { viewModel.wipeCorruptedStore() },
                            { message -> viewModel.noteAuthFailure(message) },
                        )
                    },
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(containerColor = Danger),
                ) { Text("Wipe and restore from recovery phrase") }
            }
        }
    }
}

@Composable
private fun OnboardingScreen(state: WalletUiState, viewModel: WalletViewModel) {
    var importing by remember { mutableStateOf(false) }
    var phrase by remember { mutableStateOf("") }
    var verifyingBackup by remember { mutableStateOf(false) }
    var quizPositions by remember { mutableStateOf(emptyList<Int>()) }
    var quizAnswers by remember { mutableStateOf(listOf("", "", "")) }
    var quizError by remember { mutableStateOf<String?>(null) }
    val pending = state.pendingMnemonic
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current

    Column(
        Modifier
            .fillMaxSize()
            .safeDrawingPadding()
            .imePadding()
            .dismissKeyboardOnTap()
            .padding(28.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Spacer(Modifier.height(24.dp))
        when {
            pending != null && verifyingBackup -> {
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text("Verify backup", fontSize = 26.sp, fontWeight = FontWeight.SemiBold, color = Ink)
                    Text("Enter the requested words from your recovery phrase.", color = Muted)
                    quizPositions.forEachIndexed { index, position ->
                        val lastQuizField = index == quizPositions.lastIndex
                        OutlinedTextField(
                            value = quizAnswers.getOrElse(index) { "" },
                            onValueChange = { value ->
                                quizAnswers = quizAnswers.toMutableList().also { answers ->
                                    if (index in answers.indices) answers[index] = value
                                }
                                quizError = null
                            },
                            modifier = Modifier.fillMaxWidth(),
                            label = { Text("Word #$position") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(
                                capitalization = KeyboardCapitalization.None,
                                autoCorrectEnabled = false,
                                keyboardType = KeyboardType.Password,
                                imeAction = if (lastQuizField) ImeAction.Done else ImeAction.Next,
                            ),
                            keyboardActions = KeyboardActions(
                                onNext = { focusManager.moveFocus(FocusDirection.Down) },
                                onDone = {
                                    focusManager.clearFocus()
                                    keyboard?.hide()
                                },
                            ),
                            visualTransformation = VisualTransformation.None,
                        )
                    }
                    OutlinedButton(
                        onClick = {
                            verifyingBackup = false
                            quizAnswers = listOf("", "", "")
                            quizError = null
                        },
                        modifier = Modifier.fillMaxWidth(),
                    ) { Text("Back to words", color = Ink) }
                    Button(
                        onClick = {
                            if (BackupQuiz.verify(pending, quizPositions, quizAnswers)) {
                                viewModel.confirmCreate()
                            } else {
                                quizError = "Those words do not match your recovery phrase."
                            }
                        },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Verify") }
                    quizError?.let { Text(it, color = Danger) }
                }
            }
            pending != null -> {
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text("Write these 12 words down", fontSize = 26.sp, fontWeight = FontWeight.SemiBold, color = Ink)
                    Text("Anyone with this phrase can spend your Dogecoin. Store it offline.", color = Muted)
                    pending.split(" ").chunked(2).forEachIndexed { row, words ->
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                            words.forEachIndexed { col, word ->
                                val index = row * 2 + col + 1
                                Text(
                                    "$index  $word",
                                    modifier = Modifier.weight(1f).background(Card, RoundedCornerShape(12.dp)).padding(12.dp),
                                    color = Ink,
                                )
                            }
                        }
                    }
                    Button(
                        onClick = {
                            quizPositions = BackupQuiz.positions()
                            quizAnswers = listOf("", "", "")
                            quizError = null
                            verifyingBackup = true
                        },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Continue") }
                }
            }
            importing -> {
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text("Import wallet", fontSize = 26.sp, fontWeight = FontWeight.SemiBold, color = Ink)
                    OutlinedTextField(
                        value = phrase,
                        onValueChange = { phrase = it },
                        modifier = Modifier.fillMaxWidth().height(140.dp),
                        placeholder = { Text("12–24 word recovery phrase") },
                        keyboardOptions = KeyboardOptions(
                            capitalization = KeyboardCapitalization.None,
                            autoCorrectEnabled = false,
                            keyboardType = KeyboardType.Password,
                            imeAction = ImeAction.Done,
                        ),
                        keyboardActions = KeyboardActions(
                            onDone = {
                                focusManager.clearFocus()
                                keyboard?.hide()
                            },
                        ),
                        visualTransformation = VisualTransformation.None,
                    )
                    Button(
                        onClick = { viewModel.importMnemonic(phrase) },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Import") }
                    TextButton(onClick = { importing = false }) { Text("Back") }
                }
            }
            else -> {
                Column {
                    Text("Dogewallet", fontSize = 42.sp, fontWeight = FontWeight.SemiBold, color = Ink)
                    Text("The simplest Dogecoin wallet.", fontSize = 18.sp, color = Muted, modifier = Modifier.padding(top = 8.dp))
                }
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Button(
                        onClick = { viewModel.beginCreate() },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Create wallet") }
                    OutlinedButton(onClick = { importing = true }, modifier = Modifier.fillMaxWidth()) {
                        Text("Import recovery phrase", color = Ink)
                    }
                }
            }
        }
        state.error?.let { Text(it, color = Danger) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HomeScreen(
    state: WalletUiState,
    viewModel: WalletViewModel,
    authenticate: (title: String, subtitle: String, onSuccess: () -> Unit, onFailure: (String) -> Unit) -> Unit,
) {
    var showReceive by remember { mutableStateOf(false) }
    var showSend by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    val lifecycleOwner = LocalLifecycleOwner.current
    var homeResumed by remember {
        mutableStateOf(lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED))
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> {
                    homeResumed = true
                    viewModel.refreshOnForegroundResume()
                }
                Lifecycle.Event.ON_PAUSE -> homeResumed = false
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    if (showSend) {
        SendScreen(state, viewModel, authenticate) { showSend = false }
        return
    }

    LaunchedEffect(homeResumed, showReceive, showSettings) {
        if (!homeResumed || showReceive || showSettings) return@LaunchedEffect
        while (true) {
            delay(viewModel.foregroundRefreshIntervalMs())
            viewModel.refresh(silent = true)
        }
    }

    LaunchedEffect(state.sendConfirmation) {
        if (state.sendConfirmation != null) {
            delay(5_000)
            viewModel.clearSendConfirmation()
        }
    }

    Scaffold(
        containerColor = Paper,
        topBar = {
            TopAppBar(
                title = { Text("Dogewallet") },
                actions = {
                    val refreshSpin = rememberInfiniteTransition(label = "refresh")
                    val refreshRotation by refreshSpin.animateFloat(
                        initialValue = 0f,
                        targetValue = 360f,
                        animationSpec = infiniteRepeatable(
                            animation = tween(durationMillis = 900, easing = LinearEasing),
                            repeatMode = RepeatMode.Restart,
                        ),
                        label = "refreshRotation",
                    )
                    IconButton(
                        onClick = { viewModel.refresh() },
                        enabled = !state.refreshing,
                    ) {
                        Icon(
                            Icons.Rounded.Refresh,
                            contentDescription = "Refresh",
                            modifier = Modifier.rotate(if (state.refreshing) refreshRotation else 0f),
                        )
                    }
                    IconButton(onClick = { showSettings = true }) {
                        Icon(Icons.Outlined.Settings, contentDescription = "Settings")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Paper),
            )
        },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = state.refreshing,
            onRefresh = { viewModel.refresh() },
            modifier = Modifier.padding(padding).fillMaxSize(),
        ) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                if (state.network.isTestnet) TestnetBadge()
                state.sendConfirmation?.let { confirmation ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(Gold.copy(alpha = 0.18f), RoundedCornerShape(12.dp))
                            .clickable { viewModel.clearSendConfirmation() }
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            "Sent ${Amount.formatDoge(confirmation.amountKoinu)} DOGE",
                            fontWeight = FontWeight.SemiBold,
                            color = Ink,
                        )
                        Text(shortTx(confirmation.txid), color = Muted, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                    }
                }
                Text("Balance", color = Muted)
                Text(
                    "${Amount.formatDoge(state.balanceKoinu)} DOGE",
                    fontSize = 40.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink,
                )
                BalanceFreshnessCaption(state)
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
                    Button(
                        onClick = { showSend = true },
                        modifier = Modifier.weight(1f),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Send") }
                    OutlinedButton(onClick = { showReceive = true }, modifier = Modifier.weight(1f)) {
                        Text("Receive", color = Ink)
                    }
                }
                Text("Activity", fontWeight = FontWeight.SemiBold, color = Ink)
                if (state.history.isEmpty()) {
                    Text("No transactions yet.", color = Muted)
                } else {
                    state.history.forEach { item ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Column {
                                Text(if (item.incoming) "Received" else "Sent", color = Ink, fontWeight = FontWeight.Medium)
                                Text(shortTx(item.txid), color = Muted, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                            }
                            Text(
                                "${if (item.incoming) "+" else ""}${Amount.formatDoge(item.amountKoinu)}",
                                color = if (item.incoming) Gold else Ink,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }
                }
                state.error?.let { Text(it, color = Danger) }
                Text(
                    "Dogewallet v${BuildConfig.VERSION_NAME}",
                    color = Muted,
                    fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
                )
            }
        }
    }

    if (showReceive) ReceiveDialog(state) { showReceive = false }
    if (showSettings) SettingsDialog(state, viewModel, authenticate) { showSettings = false }
}

@Composable
private fun BalanceFreshnessCaption(state: WalletUiState) {
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(state.lastSyncedAtMs, state.refreshing, state.isRateLimited) {
        nowMs = System.currentTimeMillis()
        while (true) {
            delay(30_000)
            nowMs = System.currentTimeMillis()
        }
    }
    val label = BalanceFreshness.label(
        isRefreshing = state.refreshing,
        isRateLimited = state.isRateLimited,
        lastSyncedAtMs = state.lastSyncedAtMs,
        nowMs = nowMs,
    ) ?: return
    Text(label, color = Muted, fontSize = 12.sp)
}

@Composable
private fun ReceiveDialog(state: WalletUiState, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val bitmap = remember(state.address) { QrSupport.bitmap(state.address) }
    var copied by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        title = { Text("Receive") },
        properties = SecureDialogProperties,
        text = {
            EnforceSecureDialogWindow()
            Column(
                modifier = Modifier.safeDrawingPadding().verticalScroll(rememberScrollState()),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (state.network.isTestnet) TestnetBadge()
                Image(bitmap.asImageBitmap(), contentDescription = "Receive QR", modifier = Modifier.size(220.dp))
                Text(state.address, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                Button(onClick = {
                    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(ClipData.newPlainText("Dogecoin address", state.address))
                    copied = true
                }) { Text(if (copied) "Copied" else "Copy address") }
                Text(
                    PrivacyNotice.SINGLE_ADDRESS,
                    color = Muted,
                    fontSize = 12.sp,
                )
            }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SendScreen(
    state: WalletUiState,
    viewModel: WalletViewModel,
    authenticate: (title: String, subtitle: String, onSuccess: () -> Unit, onFailure: (String) -> Unit) -> Unit,
    onDismiss: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var recipient by remember { mutableStateOf("") }
    var amount by remember { mutableStateOf("") }
    var sendMax by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<SendPreview?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var scanning by remember { mutableStateOf(false) }
    var scanError by remember { mutableStateOf<String?>(null) }
    var sendBusy by remember { mutableStateOf(false) }
    var saveAddress by remember { mutableStateOf(false) }
    var saveLabel by remember { mutableStateOf("") }
    val sendInFlight = sendBusy || state.isPreparingSend || state.isSending
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val sendScrollState = rememberScrollState()
    val savedForNetwork = SavedAddressBook.forNetwork(state.savedAddresses, state.network)
    val parsedRecipient = runCatching { DogecoinAddress.parsePaymentUri(recipient, state.network).first }.getOrNull()
    val savedMatch = parsedRecipient?.let { SavedAddressBook.find(state.savedAddresses, it, state.network) }
    val canOfferSave = parsedRecipient != null && savedMatch == null
    fun dismissKeyboard() {
        focusManager.clearFocus(force = true)
        keyboard?.hide()
    }
    fun persistSavedAddressIfNeeded() {
        val address = parsedRecipient ?: return
        if (!saveAddress || !canOfferSave) return
        runCatching { viewModel.saveAddress(address, saveLabel) }
            .onFailure { error = it.message ?: "Could not save the address." }
    }
    fun startReviewOrConfirm() {
        dismissKeyboard()
        if (sendBusy || state.isPreparingSend || state.isSending) return
        if (saveAddress && canOfferSave && saveLabel.trim().isEmpty()) {
            error = "Enter a short label."
            return
        }
        sendBusy = true
        scope.launch {
            try {
                if (state.isSending) {
                    sendBusy = false
                    return@launch
                }
                val current = preview
                if (current == null) {
                    preview = viewModel.previewSend(recipient, amount, sendMax)
                    error = null
                    sendBusy = false
                } else {
                    authenticate(
                        "Confirm send",
                        "Confirm it is you before Dogewallet signs this transaction.",
                        onSuccess@{
                            if (state.isSending) {
                                sendBusy = false
                                return@onSuccess
                            }
                            scope.launch {
                                try {
                                    viewModel.confirmSend(current)
                                    persistSavedAddressIfNeeded()
                                    onDismiss()
                                } catch (e: Exception) {
                                    error = e.message ?: "Could not send."
                                } finally {
                                    sendBusy = false
                                }
                            }
                        },
                        { message ->
                            error = message
                            sendBusy = false
                        },
                    )
                }
            } catch (e: Exception) {
                error = e.message ?: "Could not send."
                sendBusy = false
            }
        }
    }
    BackHandler(enabled = true) { if (!sendInFlight) onDismiss() }
    LaunchedEffect(preview) {
        if (preview != null) {
            dismissKeyboard()
            sendScrollState.animateScrollTo(sendScrollState.maxValue)
        }
    }
    LaunchedEffect(error) {
        if (error != null) {
            sendScrollState.animateScrollTo(0)
        }
    }
    LaunchedEffect(state.sendDraftEpoch, state.network) {
        recipient = ""
        amount = ""
        sendMax = false
        preview = null
        error = null
        scanning = false
        scanError = null
        sendBusy = false
        saveAddress = false
        saveLabel = ""
    }
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            scanError = null
            scanning = true
        } else {
            error = "Camera permission is needed to scan a QR code."
        }
    }

    fun applyPayment(raw: String): Boolean {
        return try {
            val parsed = DogecoinAddress.parsePaymentUri(raw, state.network)
            recipient = parsed.first
            parsed.second?.let {
                amount = Amount.formatDoge(it)
                sendMax = false
            }
            preview = null
            error = null
            scanError = null
            true
        } catch (caught: Exception) {
            error = caught.message?.takeIf { it.isNotBlank() }
                ?: "That is not a valid Dogecoin address for ${state.network.displayName}."
            false
        }
    }

    Scaffold(
        containerColor = Paper,
        topBar = {
            TopAppBar(
                title = { Text("Send DOGE") },
                navigationIcon = {
                    IconButton(onClick = onDismiss, enabled = !sendInFlight) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Paper),
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .imePadding()
                .navigationBarsPadding()
                .verticalScroll(sendScrollState)
                .dismissKeyboardOnTap()
                .padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            error?.let {
                Text(it, color = Danger, fontWeight = FontWeight.SemiBold)
            }
            if (state.network.isTestnet) TestnetBadge()
            if (savedForNetwork.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    savedForNetwork.forEach { saved ->
                        Row(
                            modifier = Modifier
                                .background(Card, RoundedCornerShape(50))
                                .padding(start = 12.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                saved.label,
                                color = Ink,
                                modifier = Modifier.clickable {
                                    recipient = saved.address
                                    preview = null
                                    error = null
                                    saveAddress = false
                                },
                            )
                            TextButton(onClick = { viewModel.removeSavedAddress(saved.address) }) {
                                Text("×", color = Muted)
                            }
                        }
                    }
                }
            }
            OutlinedTextField(
                recipient,
                {
                    recipient = it
                    preview = null
                    error = null
                },
                label = { Text("Recipient") },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                keyboardOptions = KeyboardOptions(
                    capitalization = KeyboardCapitalization.None,
                    autoCorrectEnabled = false,
                    imeAction = ImeAction.Next,
                ),
                keyboardActions = KeyboardActions(
                    onNext = { focusManager.moveFocus(FocusDirection.Down) },
                ),
            )
            Row {
                TextButton(onClick = {
                    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    val text = clipboard.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString().orEmpty()
                    applyPayment(text)
                }) { Text("Paste") }
                TextButton(onClick = {
                    val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED
                    if (granted) {
                        scanError = null
                        scanning = true
                    } else {
                        cameraPermission.launch(Manifest.permission.CAMERA)
                    }
                }) { Text("Scan") }
            }
            if (canOfferSave) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text("Save address", color = Ink)
                    Switch(checked = saveAddress, onCheckedChange = { saveAddress = it })
                }
                if (saveAddress) {
                    OutlinedTextField(
                        saveLabel,
                        { saveLabel = it.take(SavedAddressBook.MAX_LABEL_LENGTH) },
                        label = { Text("Label") },
                        modifier = Modifier.fillMaxWidth(),
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(
                            capitalization = KeyboardCapitalization.Words,
                            imeAction = ImeAction.Done,
                        ),
                        keyboardActions = KeyboardActions(
                            onDone = {
                                focusManager.clearFocus()
                                keyboard?.hide()
                            },
                        ),
                    )
                    TextButton(onClick = {
                        try {
                            viewModel.saveAddress(parsedRecipient ?: recipient, saveLabel)
                            saveAddress = false
                            saveLabel = ""
                            error = null
                        } catch (e: Exception) {
                            error = e.message ?: "Could not save the address."
                        }
                    }) { Text("Save") }
                }
            }
            OutlinedTextField(
                amount,
                { amount = it; sendMax = false; preview = null },
                label = { Text("Amount in DOGE") },
                enabled = !sendMax,
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.Decimal,
                    imeAction = ImeAction.Done,
                ),
                keyboardActions = KeyboardActions(
                    onDone = { startReviewOrConfirm() },
                ),
            )
            TextButton(onClick = {
                dismissKeyboard()
                sendMax = !sendMax
                if (sendMax) amount = ""
                preview = null
            }) { Text(if (sendMax) "Clear max" else "Max") }
            preview?.let {
                val reviewSaved = SavedAddressBook.find(state.savedAddresses, it.recipient, state.network)
                reviewSaved?.let { saved ->
                    Text(saved.label, color = Muted, fontSize = 12.sp)
                }
                Text("Recipient", color = Muted, fontSize = 12.sp)
                Text(it.recipient, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                Text("Amount  ${Amount.formatDoge(it.amountKoinu)} DOGE")
                Text("Network fee  ${Amount.formatDoge(it.feeKoinu)} DOGE")
                if (it.changeKoinu > 0) Text("Change  ${Amount.formatDoge(it.changeKoinu)} DOGE")
                if (it.highFeeWarning) {
                    Text(
                        "High fee warning: this transaction pays ${Amount.formatDoge(it.feeKoinu)} DOGE in fees. Confirm only if you intend to pay this fee.",
                        color = Danger,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
            Button(
                onClick = { startReviewOrConfirm() },
                enabled = !sendInFlight,
                modifier = Modifier.fillMaxWidth(),
                colors = ButtonDefaults.buttonColors(containerColor = Ink),
            ) {
                Text(if (preview == null) "Review" else "Confirm send")
            }
        }
    }

    if (scanning) {
        Dialog(
            onDismissRequest = { scanning = false },
            properties = DialogProperties(
                securePolicy = SecureFlagPolicy.SecureOn,
                usePlatformDefaultWidth = false,
                decorFitsSystemWindows = false,
            ),
        ) {
            EnforceSecureDialogWindow()
            Box(Modifier.fillMaxSize().background(Color.Black)) {
                QrCamera(
                    onCode = { code ->
                        if (applyPayment(code)) {
                            scanning = false
                        } else {
                            scanError = "That QR code is not a valid Dogecoin address for ${state.network.displayName}."
                        }
                    },
                    onError = { message -> scanError = message },
                )
                Column(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Color.Black.copy(alpha = 0.72f)).padding(24.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text("Scan a Dogecoin address QR", color = Color.White, fontWeight = FontWeight.SemiBold)
                    scanError?.let { Text(it, color = Color(0xFFFFB4A8)) }
                    TextButton(onClick = { scanning = false }) { Text("Cancel", color = Color.White) }
                }
            }
        }
    }
}

@Composable
private fun SettingsDialog(
    state: WalletUiState,
    viewModel: WalletViewModel,
    authenticate: (title: String, subtitle: String, onSuccess: () -> Unit, onFailure: (String) -> Unit) -> Unit,
    onDismiss: () -> Unit,
) {
    var api by remember(state.apiBaseUrl) { mutableStateOf(state.apiBaseUrl) }
    var confirmWipe by remember { mutableStateOf(false) }
    var settingsError by remember { mutableStateOf<String?>(null) }
    var revealSession by remember { mutableStateOf(RevealSession.hidden) }
    var nowMs by remember { mutableStateOf(System.currentTimeMillis()) }
    val lifecycleOwner = LocalLifecycleOwner.current

    fun clearReveal() {
        revealSession = RevealSessionMachine.dismiss(revealSession)
    }

    fun dismissSettings() {
        clearReveal()
        onDismiss()
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE || event == Lifecycle.Event.ON_STOP) {
                revealSession = RevealSessionMachine.backgroundOrLock(revealSession)
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            revealSession = RevealSessionMachine.dismiss(revealSession)
        }
    }

    LaunchedEffect(state.locked) {
        if (state.locked) {
            revealSession = RevealSessionMachine.backgroundOrLock(revealSession)
        }
    }

    LaunchedEffect(revealSession.phrase, revealSession.expiresAtEpochMs) {
        while (revealSession.phrase != null) {
            nowMs = System.currentTimeMillis()
            revealSession = RevealSessionMachine.tick(revealSession, nowMs)
            if (revealSession.phrase == null) break
            delay(1_000)
        }
    }

    AlertDialog(
        onDismissRequest = { dismissSettings() },
        modifier = Modifier.imePadding(),
        confirmButton = { TextButton(onClick = { dismissSettings() }) { Text("Done") } },
        title = { Text("Settings") },
        properties = SecureDialogProperties,
        text = {
            EnforceSecureDialogWindow()
            val focusManager = LocalFocusManager.current
            val keyboard = LocalSoftwareKeyboardController.current
            Column(
                modifier = Modifier
                    .safeDrawingPadding()
                    .verticalScroll(rememberScrollState())
                    .dismissKeyboardOnTap()
                    .padding(bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (state.network.isTestnet) TestnetBadge()
                Text(PrivacyNotice.SINGLE_ADDRESS, color = Muted, fontSize = 12.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { viewModel.setNetwork(DogecoinNetwork.MAINNET) }) { Text("Mainnet") }
                    OutlinedButton(onClick = { viewModel.setNetwork(DogecoinNetwork.TESTNET) }) { Text("Testnet") }
                }
                OutlinedTextField(
                    api,
                    { api = it },
                    label = { Text("API base URL") },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.None,
                        autoCorrectEnabled = false,
                        keyboardType = KeyboardType.Uri,
                        imeAction = ImeAction.Done,
                    ),
                    keyboardActions = KeyboardActions(
                        onDone = {
                            focusManager.clearFocus()
                            keyboard?.hide()
                        },
                    ),
                )
                TextButton(onClick = {
                    authenticate(
                        "Save API URL",
                        "Confirm it is you before changing the Dogewallet API URL.",
                        {
                            try {
                                viewModel.setApiBaseUrl(api)
                                settingsError = null
                            } catch (e: Exception) {
                                settingsError = e.message ?: "API URL must use https:// and include a host."
                            }
                        },
                        { message -> settingsError = message },
                    )
                }) { Text("Save API URL") }
                TextButton(onClick = {
                    authenticate(
                        "Reveal recovery phrase",
                        "Confirm it is you before Dogewallet shows the phrase.",
                        {
                            val phrase = viewModel.revealMnemonic()
                            if (phrase != null) {
                                nowMs = System.currentTimeMillis()
                                revealSession = RevealSessionMachine.reveal(phrase, nowMs)
                            }
                        },
                        { message -> settingsError = message },
                    )
                }) { Text("Reveal recovery phrase") }
                settingsError?.let { Text(it, color = Danger) }
                revealSession.phrase?.let { phrase ->
                    Text(phrase, fontFamily = FontFamily.Monospace)
                    Text("Auto-hides in ${revealSession.remainingSeconds(nowMs)}s", color = Muted, fontSize = 12.sp)
                    TextButton(onClick = { revealSession = RevealSessionMachine.hide(revealSession) }) { Text("Hide phrase") }
                }
                TextButton(onClick = { confirmWipe = true }) { Text("Wipe wallet", color = Danger) }
                Text("Dogewallet v${BuildConfig.VERSION_NAME}", color = Muted, fontSize = 12.sp)
            }
        },
    )
    if (confirmWipe) {
        AlertDialog(
            onDismissRequest = { confirmWipe = false },
            confirmButton = {
                TextButton(onClick = {
                    authenticate(
                        "Wipe wallet",
                        "Confirm it is you before deleting this wallet.",
                        {
                            viewModel.wipe()
                            confirmWipe = false
                            dismissSettings()
                        },
                        { message ->
                            settingsError = message
                            confirmWipe = false
                        },
                    )
                }) { Text("Wipe", color = Danger) }
            },
            dismissButton = { TextButton(onClick = { confirmWipe = false }) { Text("Cancel") } },
            title = { Text("Wipe wallet?") },
            properties = SecureDialogProperties,
            text = {
                EnforceSecureDialogWindow()
                Text("This deletes the wallet from this device.", modifier = Modifier.safeDrawingPadding())
            },
        )
    }
}

@Composable
private fun QrCamera(onCode: (String) -> Unit, onError: (String) -> Unit) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val previewView = remember {
        PreviewView(context).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
    }
    val currentOnCode by rememberUpdatedState(onCode)
    val currentOnError by rememberUpdatedState(onError)
    DisposableEffect(lifecycleOwner) {
        val analysisExecutor = Executors.newSingleThreadExecutor()
        val mainExecutor = ContextCompat.getMainExecutor(context)
        var providerFuture: ListenableFuture<ProcessCameraProvider>? = null
        try {
            providerFuture = ProcessCameraProvider.getInstance(context)
            val bindCamera = Runnable {
                try {
                    val provider = providerFuture?.get() ?: return@Runnable
                    val preview = Preview.Builder().build().also { it.setSurfaceProvider(previewView.surfaceProvider) }
                    val analysis = ImageAnalysis.Builder()
                        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                        .build()
                        .also { useCase ->
                            useCase.setAnalyzer(analysisExecutor, QrAnalyzer { code ->
                                mainExecutor.execute { currentOnCode(code) }
                            })
                        }
                    provider.unbindAll()
                    provider.bindToLifecycle(
                        lifecycleOwner,
                        CameraSelector.DEFAULT_BACK_CAMERA,
                        preview,
                        analysis,
                    )
                } catch (_: Throwable) {
                    currentOnError("Could not start the camera.")
                }
            }
            providerFuture.addListener(bindCamera, mainExecutor)
        } catch (_: Throwable) {
            currentOnError("Could not start the camera.")
        }
        onDispose {
            try {
                providerFuture?.get()?.unbindAll()
            } catch (_: Throwable) {
            }
            analysisExecutor.shutdown()
        }
    }
    AndroidView(
        modifier = Modifier.fillMaxSize(),
        factory = { previewView },
    )
}

@Composable
private fun TestnetBadge() {
    Text(
        "TESTNET",
        color = Testnet,
        fontWeight = FontWeight.Bold,
        fontSize = 12.sp,
        modifier = Modifier.background(Testnet.copy(alpha = 0.12f), RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp),
    )
}

private fun shortTx(txid: String): String =
    if (txid.length <= 16) txid else "${txid.take(8)}…${txid.takeLast(8)}"

private val SecureDialogProperties = DialogProperties(
    securePolicy = SecureFlagPolicy.SecureOn,
    decorFitsSystemWindows = false,
)

@Composable
private fun Modifier.dismissKeyboardOnTap(): Modifier {
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    return clickable(
        indication = null,
        interactionSource = remember { MutableInteractionSource() },
    ) {
        focusManager.clearFocus()
        keyboard?.hide()
    }
}

@Composable
private fun EnforceSecureDialogWindow() {
    val view = LocalView.current
    SideEffect {
        (view.parent as? DialogWindowProvider)?.window?.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
    }
}
