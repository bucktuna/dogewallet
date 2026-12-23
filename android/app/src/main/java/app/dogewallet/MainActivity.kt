package app.dogewallet

import android.app.KeyguardManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import app.dogewallet.core.DeviceAuth

class MainActivity : FragmentActivity() {
    private val viewModel: WalletViewModel by viewModels()
    @Volatile private var authenticating = false
    private var activePrompt: BiometricPrompt? = null
    private var authGeneration = 0
    private var userLeftApp = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        WindowCompat.setDecorFitsSystemWindows(window, false)
        applySecureWindow()
        setContent {
            DogewalletTheme {
                DogewalletRoot(
                    viewModel = viewModel,
                    authenticate = { title, subtitle, onSuccess, onFailure ->
                        authenticate(title, subtitle, onSuccess, onFailure)
                    },
                )
            }
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        userLeftApp = true
    }

    override fun onResume() {
        super.onResume()
        applySecureWindow()
        if (userLeftApp && authenticating) {
            cancelActivePrompt()
            viewModel.lockIfNeeded()
        }
        userLeftApp = false
    }

    override fun onStop() {
        super.onStop()
        if (isChangingConfigurations) return
        // ConfirmDeviceCredentialActivity stops this activity while the PIN/pattern
        // prompt is still in flight. Cancelling here drops onAuthenticationSucceeded.
        if (authenticating && !userLeftApp) return
        if (authenticating) {
            cancelActivePrompt()
        }
        if (!authenticating) {
            viewModel.lockIfNeeded()
        }
    }

    private fun applySecureWindow() {
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    private fun authenticate(
        title: String,
        subtitle: String,
        onSuccess: () -> Unit,
        onFailure: (String) -> Unit,
    ) {
        if (!canAuthenticate()) {
            onFailure("Set a screen lock, PIN, pattern, or biometric unlock before using Dogewallet.")
            return
        }
        if (authenticating) {
            cancelActivePrompt()
        }
        authenticating = true
        val generation = ++authGeneration
        try {
            val prompt = BiometricPrompt(
                this,
                ContextCompat.getMainExecutor(this),
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        if (generation != authGeneration) return
                        authenticating = false
                        activePrompt = null
                        if (!lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) {
                            viewModel.lockIfNeeded()
                            return
                        }
                        onSuccess()
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        if (generation != authGeneration) return
                        authenticating = false
                        activePrompt = null
                        onFailure(DeviceAuth.errorMessage(errorCode, errString.toString()))
                        if (!lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) {
                            viewModel.lockIfNeeded()
                        }
                    }

                    override fun onAuthenticationFailed() {
                        // Keep the prompt open; do not treat a single mismatch as success.
                    }
                },
            )
            activePrompt = prompt
            val builder = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setSubtitle(subtitle)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setAllowedAuthenticators(DeviceAuth.api30AllowedAuthenticators())
            } else {
                @Suppress("DEPRECATION")
                builder.setDeviceCredentialAllowed(true)
            }
            prompt.authenticate(builder.build())
        } catch (error: Exception) {
            if (generation == authGeneration) {
                authenticating = false
                activePrompt = null
            }
            onFailure(error.message?.takeIf { it.isNotBlank() } ?: "Could not start authentication. Try again.")
        }
    }

    private fun cancelActivePrompt() {
        authGeneration += 1
        try {
            activePrompt?.cancelAuthentication()
        } catch (_: Exception) {
            // The prompt may already be gone after a silent system dismiss.
        }
        activePrompt = null
        authenticating = false
    }

    private fun canAuthenticate(): Boolean {
        val biometric = BiometricManager.from(this)
        val keyguard = getSystemService(KeyguardManager::class.java)
        val deviceSecure = keyguard?.isDeviceSecure == true
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            DeviceAuth.canAuthenticate(
                sdkInt = Build.VERSION.SDK_INT,
                api30CanAuthenticate = biometric.canAuthenticate(DeviceAuth.api30AllowedAuthenticators()),
                biometricWeakCanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                deviceSecure = deviceSecure,
            )
        } else {
            DeviceAuth.canAuthenticate(
                sdkInt = Build.VERSION.SDK_INT,
                api30CanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                biometricWeakCanAuthenticate = biometric.canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
                ),
                deviceSecure = deviceSecure,
            )
        }
    }
}
