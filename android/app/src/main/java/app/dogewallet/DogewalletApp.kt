package app.dogewallet

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.dogewallet.core.Amount
import app.dogewallet.core.DogecoinAddress
import app.dogewallet.core.DogecoinNetwork
import app.dogewallet.core.SendPreview
import java.util.concurrent.Executors
import kotlinx.coroutines.launch

private val Paper = Color(0xFFF8F4EC)
private val Ink = Color(0xFF1A1612)
private val Muted = Color(0xFF7A7268)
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
    authenticate: (onSuccess: () -> Unit) -> Unit,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    Box(Modifier.fillMaxSize().background(Paper)) {
        if (state.hasWallet) {
            HomeScreen(state, viewModel, authenticate)
        } else {
            OnboardingScreen(state, viewModel)
        }
    }
}

@Composable
private fun OnboardingScreen(state: WalletUiState, viewModel: WalletViewModel) {
    var importing by remember { mutableStateOf(false) }
    var phrase by remember { mutableStateOf("") }
    var saved by remember { mutableStateOf(false) }
    val pending = state.pendingMnemonic

    Column(
        Modifier.fillMaxSize().padding(28.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Spacer(Modifier.height(24.dp))
        when {
            pending != null -> {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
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
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Switch(checked = saved, onCheckedChange = { saved = it })
                        Text("I saved my recovery phrase", modifier = Modifier.padding(start = 8.dp), color = Ink)
                    }
                    Button(
                        onClick = { viewModel.confirmCreate() },
                        enabled = saved,
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(containerColor = Ink),
                    ) { Text("Continue") }
                }
            }
            importing -> {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Text("Import wallet", fontSize = 26.sp, fontWeight = FontWeight.SemiBold, color = Ink)
                    OutlinedTextField(
                        value = phrase,
                        onValueChange = { phrase = it },
                        modifier = Modifier.fillMaxWidth().height(140.dp),
                        placeholder = { Text("12-word recovery phrase") },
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
    authenticate: (onSuccess: () -> Unit) -> Unit,
) {
    var showReceive by remember { mutableStateOf(false) }
    var showSend by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }

    Scaffold(
        containerColor = Paper,
        topBar = {
            TopAppBar(
                title = { Text("Dogewallet") },
                actions = {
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
                Text("Balance", color = Muted)
                Text(
                    "${Amount.formatDoge(state.balanceKoinu)} DOGE",
                    fontSize = 40.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink,
                )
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
            }
        }
    }

    if (showReceive) ReceiveDialog(state) { showReceive = false }
    if (showSend) SendDialog(state, viewModel) { showSend = false }
    if (showSettings) SettingsDialog(state, viewModel, authenticate) { showSettings = false }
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
        text = {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (state.network.isTestnet) TestnetBadge()
                Image(bitmap.asImageBitmap(), contentDescription = "Receive QR", modifier = Modifier.size(220.dp))
                Text(state.address, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                Button(onClick = {
                    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clipboard.setPrimaryClip(ClipData.newPlainText("Dogecoin address", state.address))
                    copied = true
                }) { Text(if (copied) "Copied" else "Copy address") }
            }
        },
    )
}

@Composable
private fun SendDialog(state: WalletUiState, viewModel: WalletViewModel, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var recipient by remember { mutableStateOf("") }
    var amount by remember { mutableStateOf("") }
    var sendMax by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<SendPreview?>(null) }
    var txid by remember { mutableStateOf<String?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var scanning by remember { mutableStateOf(false) }
    var scanError by remember { mutableStateOf<String?>(null) }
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
        } catch (_: Exception) {
            error = "That is not a valid Dogecoin address for ${state.network.displayName}."
            false
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = {
                if (txid != null) {
                    onDismiss()
                    return@TextButton
                }
                scope.launch {
                    try {
                        val current = preview
                        if (current == null) {
                            preview = viewModel.previewSend(recipient, amount, sendMax)
                        } else {
                            txid = viewModel.confirmSend(current).txid
                        }
                        error = null
                    } catch (e: Exception) {
                        error = e.message ?: "Could not send."
                    }
                }
            }) { Text(if (txid != null) "Done" else if (preview == null) "Review" else "Confirm send") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Close") } },
        title = { Text("Send") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (state.network.isTestnet) TestnetBadge()
                OutlinedTextField(
                    recipient,
                    { recipient = it; preview = null; error = null },
                    label = { Text("Recipient") },
                    modifier = Modifier.fillMaxWidth(),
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
                OutlinedTextField(
                    amount,
                    { amount = it; sendMax = false; preview = null },
                    label = { Text("Amount in DOGE") },
                    enabled = !sendMax,
                    modifier = Modifier.fillMaxWidth(),
                )
                TextButton(onClick = { sendMax = true; amount = ""; preview = null }) { Text("Max") }
                preview?.let {
                    Text("Amount  ${Amount.formatDoge(it.amountKoinu)} DOGE")
                    Text("Network fee  ${Amount.formatDoge(it.feeKoinu)} DOGE")
                    if (it.changeKoinu > 0) Text("Change  ${Amount.formatDoge(it.changeKoinu)} DOGE")
                }
                txid?.let { Text(it, fontFamily = FontFamily.Monospace, fontSize = 12.sp) }
                error?.let { Text(it, color = Danger) }
            }
        },
    )

    if (scanning) {
        Dialog(
            onDismissRequest = { scanning = false },
            properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
        ) {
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
    authenticate: (onSuccess: () -> Unit) -> Unit,
    onDismiss: () -> Unit,
) {
    var api by remember(state.apiBaseUrl) { mutableStateOf(state.apiBaseUrl) }
    var confirmWipe by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
        title = { Text("Settings") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (state.network.isTestnet) TestnetBadge()
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { viewModel.setNetwork(DogecoinNetwork.MAINNET) }) { Text("Mainnet") }
                    OutlinedButton(onClick = { viewModel.setNetwork(DogecoinNetwork.TESTNET) }) { Text("Testnet") }
                }
                OutlinedTextField(api, { api = it }, label = { Text("API base URL") }, modifier = Modifier.fillMaxWidth())
                TextButton(onClick = { viewModel.setApiBaseUrl(api) }) { Text("Save API URL") }
                TextButton(onClick = { authenticate { viewModel.revealMnemonic() } }) { Text("Reveal recovery phrase") }
                state.revealedMnemonic?.let {
                    Text(it, fontFamily = FontFamily.Monospace)
                    TextButton(onClick = { viewModel.hideMnemonic() }) { Text("Hide phrase") }
                }
                TextButton(onClick = { confirmWipe = true }) { Text("Wipe wallet", color = Danger) }
            }
        },
    )
    if (confirmWipe) {
        AlertDialog(
            onDismissRequest = { confirmWipe = false },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.wipe()
                    confirmWipe = false
                    onDismiss()
                }) { Text("Wipe", color = Danger) }
            },
            dismissButton = { TextButton(onClick = { confirmWipe = false }) { Text("Cancel") } },
            title = { Text("Wipe wallet?") },
            text = { Text("This deletes the wallet from this device.") },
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
        val providerFuture = ProcessCameraProvider.getInstance(context)
        val bindCamera = Runnable {
            try {
                val provider = providerFuture.get()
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
            } catch (_: Exception) {
                currentOnError("Could not start the camera.")
            }
        }
        providerFuture.addListener(bindCamera, mainExecutor)
        onDispose {
            try {
                providerFuture.get().unbindAll()
            } catch (_: Exception) {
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
