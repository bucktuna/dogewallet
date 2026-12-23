package app.dogewallet

import android.app.KeyguardManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import app.dogewallet.core.DeviceAuth

class MainActivity : FragmentActivity() {
    private val viewModel: WalletViewModel by viewModels()
    @Volatile private var authenticating = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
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

    override fun onStop() {
        super.onStop()
        if (!authenticating) {
            viewModel.lockIfNeeded()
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
            onFailure("Authentication is already in progress. Finish or cancel the current prompt.")
            return
        }
        authenticating = true
        try {
            val prompt = BiometricPrompt(
                this,
                ContextCompat.getMainExecutor(this),
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        authenticating = false
                        onSuccess()
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        authenticating = false
                        onFailure(DeviceAuth.errorMessage(errorCode, errString.toString()))
                        if (!lifecycle.currentState.isAtLeast(androidx.lifecycle.Lifecycle.State.STARTED)) {
                            viewModel.lockIfNeeded()
                        }
                    }

                    override fun onAuthenticationFailed() {
                        // Keep the prompt open; do not treat a single mismatch as success.
                    }
                },
            )
            val builder = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setSubtitle(subtitle)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_STRONG or
                        BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL
                )
            } else {
                @Suppress("DEPRECATION")
                builder.setDeviceCredentialAllowed(true)
            }
            prompt.authenticate(builder.build())
        } catch (error: Exception) {
            authenticating = false
            onFailure(error.message?.takeIf { it.isNotBlank() } ?: "Could not start authentication. Try again.")
        }
    }

    private fun canAuthenticate(): Boolean {
        val biometric = BiometricManager.from(this)
        val keyguard = getSystemService(KeyguardManager::class.java)
        val deviceSecure = keyguard?.isDeviceSecure == true
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            DeviceAuth.canAuthenticate(
                sdkInt = Build.VERSION.SDK_INT,
                api30CanAuthenticate = biometric.canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_STRONG or
                        BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL
                ),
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
