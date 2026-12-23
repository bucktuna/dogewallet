package app.dogewallet.core

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class DeviceAuthTest {
    private val noneEnrolled = 11
    private val noHardware = 12

    @Test
    fun api30RequiresCombinedAuthenticatorSuccess() {
        assertTrue(
            DeviceAuth.canAuthenticate(
                sdkInt = 30,
                api30CanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                biometricWeakCanAuthenticate = noneEnrolled,
                deviceSecure = false,
            )
        )
        assertFalse(
            DeviceAuth.canAuthenticate(
                sdkInt = 34,
                api30CanAuthenticate = noneEnrolled,
                biometricWeakCanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                deviceSecure = true,
            )
        )
    }

    @Test
    fun api26To29AllowsBiometricWeakOrDeviceCredential() {
        assertTrue(
            DeviceAuth.canAuthenticate(
                sdkInt = 26,
                api30CanAuthenticate = noneEnrolled,
                biometricWeakCanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                deviceSecure = false,
            )
        )
        assertTrue(
            DeviceAuth.canAuthenticate(
                sdkInt = 29,
                api30CanAuthenticate = noneEnrolled,
                biometricWeakCanAuthenticate = noneEnrolled,
                deviceSecure = true,
            )
        )
        assertFalse(
            DeviceAuth.canAuthenticate(
                sdkInt = 28,
                api30CanAuthenticate = DeviceAuth.BIOMETRIC_SUCCESS,
                biometricWeakCanAuthenticate = noHardware,
                deviceSecure = false,
            )
        )
    }

    @Test
    fun api30AuthenticatorsPreferStrongBiometricsOrDeviceCredential() {
        val allowed = DeviceAuth.api30AllowedAuthenticators()
        assertEquals(
            DeviceAuth.AUTH_BIOMETRIC_STRONG or DeviceAuth.AUTH_DEVICE_CREDENTIAL,
            allowed,
        )
        assertEquals(0, allowed and DeviceAuth.AUTH_BIOMETRIC_WEAK and DeviceAuth.AUTH_BIOMETRIC_STRONG.inv())
        assertTrue(allowed and DeviceAuth.AUTH_BIOMETRIC_STRONG != 0)
        assertTrue(allowed and DeviceAuth.AUTH_DEVICE_CREDENTIAL != 0)
        assertEquals(0, allowed and (DeviceAuth.AUTH_BIOMETRIC_WEAK xor DeviceAuth.AUTH_BIOMETRIC_STRONG))
    }

    @Test
    fun errorMessagesCoverCancelLockoutAndMissingCredential() {
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_USER_CANCELED, "canceled").contains("canceled"))
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_CANCELED, "").contains("canceled"))
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_LOCKOUT, "").contains("Too many attempts"))
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_LOCKOUT_PERMANENT, "").contains("PIN, pattern, or password"))
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_NO_BIOMETRICS, "").contains("No biometrics enrolled"))
        assertTrue(DeviceAuth.errorMessage(DeviceAuth.ERROR_NO_DEVICE_CREDENTIAL, "").contains("screen lock"))
        assertEquals(
            "Authentication failed. Try again.",
            DeviceAuth.errorMessage(99, "  "),
        )
    }
}
