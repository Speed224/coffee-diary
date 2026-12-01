package dev.speed224.coffeediary

import android.accounts.Account
import android.app.Activity
import android.content.Intent
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.AuthorizationResult
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.auth.api.identity.RevokeAccessRequest
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Scope
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** 4731-4732 belong to PhotosChannel. */
private const val REQUEST_AUTHORIZE = 4741
private const val DRIVE_FILE = "https://www.googleapis.com/auth/drive.file"
private const val ACCOUNT_TYPE = "com.google"

/**
 * Platform side of `coffee_diary/google_auth` (ADR-0037): a `drive.file` access token from Google Play
 * services' AuthorizationClient. No client ID and no token are kept here; Play services caches the grant.
 */
class GoogleAuthChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "coffee_diary/google_auth")
    private val client = Identity.getAuthorizationClient(activity)
    private val scopes = listOf(Scope(DRIVE_FILE))

    /** The interactive authorization waiting for its activity result. */
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.error("failed", "Engine detached", null)
        pending = null
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "isAvailable" -> result.success(
                    GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(activity) ==
                        ConnectionResult.SUCCESS,
                )
                "driveToken" -> driveToken(call, result)
                "clearToken" -> {
                    val token = call.argument<String>("token") ?: return bad(result)
                    client.clearToken(ClearTokenRequest.builder().setToken(token).build())
                        .addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { fail(result, it) }
                }
                "revoke" -> {
                    val account = call.argument<String>("account") ?: return bad(result)
                    val request = RevokeAccessRequest.builder()
                        .setAccount(Account(account, ACCOUNT_TYPE))
                        .setScopes(scopes)
                        .build()
                    client.revokeAccess(request)
                        .addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { fail(result, it) }
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("failed", e.message, null)
        }
    }

    private fun driveToken(call: MethodCall, result: MethodChannel.Result) {
        val interactive = call.argument<Boolean>("interactive") ?: false
        if (interactive && pending != null) return result.error("busy", "Authorization in progress", null)
        val builder = AuthorizationRequest.builder().setRequestedScopes(scopes)
        call.argument<String>("account")?.let { builder.setAccount(Account(it, ACCOUNT_TYPE)) }
        client.authorize(builder.build())
            .addOnSuccessListener { auth: AuthorizationResult ->
                val intent = auth.pendingIntent
                when {
                    !auth.hasResolution() -> result.success(grant(auth))
                    !interactive || intent == null -> result.error("needsUser", null, null)
                    pending != null -> result.error("busy", "Authorization in progress", null)
                    else -> {
                        pending = result
                        try {
                            activity.startIntentSenderForResult(
                                intent.intentSender, REQUEST_AUTHORIZE, null, 0, 0, 0, null,
                            )
                        } catch (e: Exception) {
                            pending = null
                            result.error("failed", e.message, null)
                        }
                    }
                }
            }
            .addOnFailureListener { fail(result, it) }
    }

    /** Claims the consent screen's result. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_AUTHORIZE) return false
        val result = pending ?: return true
        pending = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return true
        }
        try {
            result.success(grant(client.getAuthorizationResultFromIntent(data)))
        } catch (e: Exception) {
            // ApiException maps to its code; anything else (null data, parcel) is `failed`.
            fail(result, e)
        }
        return true
    }

    /** The token and the account Play services authorized (asked for again on silent calls). */
    private fun grant(auth: AuthorizationResult): Map<String, String?> = mapOf(
        "token" to auth.accessToken,
        "account" to auth.toGoogleSignInAccount()?.account?.name,
    )

    private fun fail(result: MethodChannel.Result, e: Exception) {
        val code = when ((e as? ApiException)?.statusCode) {
            CommonStatusCodes.NETWORK_ERROR -> "offline"
            CommonStatusCodes.DEVELOPER_ERROR -> "notSetUp"
            CommonStatusCodes.SIGN_IN_REQUIRED, CommonStatusCodes.RESOLUTION_REQUIRED -> "needsUser"
            else -> "failed"
        }
        result.error(code, e.message, null)
    }

    private fun bad(result: MethodChannel.Result) = result.error("bad_args", null, null)
}
