package io.github.pesaregorg.v2ray_box

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.PluginRegistry

/** The two system prompts, which need an activity. */
internal class Permissions : PluginRegistry.ActivityResultListener {
    var activity: Activity? = null
    private val waiting = mutableListOf<(Boolean) -> Unit>()
    private var askedNotifications = false

    /** Shows the VPN consent dialog when needed and reports whether the permission is held. */
    fun requestVpn(context: Context, onResult: (Boolean) -> Unit) {
        val consent = VpnService.prepare(context) ?: return onResult(true)
        val activity = activity ?: return onResult(false)
        waiting += onResult
        if (waiting.size == 1) {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(consent, VPN_REQUEST)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != VPN_REQUEST) return false
        answer(resultCode == Activity.RESULT_OK)
        return true
    }

    /** The activity went away for good; nobody will answer the dialog. */
    fun onDetached() = answer(false)

    private fun answer(granted: Boolean) {
        val callbacks = waiting.toList()
        waiting.clear()
        callbacks.forEach { it(granted) }
    }

    /** Android 13+: without it the service runs, but its notification is hidden. Asked once per launch. */
    fun askForNotifications() {
        val activity = activity ?: return
        if (Build.VERSION.SDK_INT < 33 || askedNotifications) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (ContextCompat.checkSelfPermission(activity, permission) == PackageManager.PERMISSION_GRANTED) return
        askedNotifications = true
        ActivityCompat.requestPermissions(activity, arrayOf(permission), NOTIFICATION_REQUEST)
    }

    private companion object {
        const val VPN_REQUEST = 0x7632
        const val NOTIFICATION_REQUEST = 0x7633
    }
}
