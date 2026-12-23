package app.dogewallet.core

object DeviceAuth {
    const val BIOMETRIC_SUCCESS = 0
    const val API_R = 30
    const val AUTH_BIOMETRIC_STRONG = 0x0000000F
    const val AUTH_BIOMETRIC_WEAK = 0x000000FF
    const val AUTH_DEVICE_CREDENTIAL = 0x00008000

    fun api30AllowedAuthenticators(): Int = AUTH_BIOMETRIC_STRONG or AUTH_DEVICE_CREDENTIAL

    const val ERROR_HW_UNAVAILABLE = 1
    const val ERROR_UNABLE_TO_PROCESS = 2
    const val ERROR_TIMEOUT = 3
    const val ERROR_NO_SPACE = 4
    const val ERROR_CANCELED = 5
    const val ERROR_LOCKOUT = 7
    const val ERROR_VENDOR = 8
    const val ERROR_LOCKOUT_PERMANENT = 9
    const val ERROR_USER_CANCELED = 10
    const val ERROR_NO_BIOMETRICS = 11
    const val ERROR_HW_NOT_PRESENT = 12
    const val ERROR_NEGATIVE_BUTTON = 13
    const val ERROR_NO_DEVICE_CREDENTIAL = 14
    const val ERROR_SECURITY_UPDATE_REQUIRED = 15

    fun canAuthenticate(
        sdkInt: Int,
        api30CanAuthenticate: Int,
        biometricWeakCanAuthenticate: Int,
        deviceSecure: Boolean,
    ): Boolean {
        return if (sdkInt >= API_R) {
            api30CanAuthenticate == BIOMETRIC_SUCCESS
        } else {
            biometricWeakCanAuthenticate == BIOMETRIC_SUCCESS || deviceSecure
        }
    }

    fun errorMessage(errorCode: Int, errString: String?): String {
        val fallback = errString?.trim().orEmpty()
        return when (errorCode) {
            ERROR_HW_UNAVAILABLE ->
                "Biometric hardware is unavailable. Try again or use your PIN, pattern, or password."
            ERROR_UNABLE_TO_PROCESS ->
                "Could not process authentication. Try again."
            ERROR_TIMEOUT ->
                "Authentication timed out. Try again."
            ERROR_NO_SPACE ->
                "Not enough storage to complete authentication. Free space and try again."
            ERROR_CANCELED, ERROR_USER_CANCELED, ERROR_NEGATIVE_BUTTON ->
                "Authentication was canceled. Unlock Dogewallet to continue."
            ERROR_LOCKOUT ->
                "Too many attempts. Wait and try again, or use your PIN, pattern, or password."
            ERROR_VENDOR ->
                fallback.ifBlank { "Authentication failed. Try again." }
            ERROR_LOCKOUT_PERMANENT ->
                "Biometric unlock is locked. Use your PIN, pattern, or password."
            ERROR_NO_BIOMETRICS ->
                "No biometrics enrolled. Use your PIN, pattern, or password, or enroll a biometric."
            ERROR_HW_NOT_PRESENT ->
                "This device has no biometric hardware. Use your PIN, pattern, or password."
            ERROR_NO_DEVICE_CREDENTIAL ->
                "Set a screen lock, PIN, pattern, or password before using Dogewallet."
            ERROR_SECURITY_UPDATE_REQUIRED ->
                "A security update is required before authentication can continue."
            else ->
                fallback.ifBlank { "Authentication failed. Try again." }
        }
    }
}
