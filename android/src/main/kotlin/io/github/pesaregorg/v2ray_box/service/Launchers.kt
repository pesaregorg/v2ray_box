package io.github.pesaregorg.v2ray_box.service

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.Status
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.data.StateListener
import io.github.pesaregorg.v2ray_box.data.Storage
import io.github.pesaregorg.v2ray_box.data.VpnState
import io.github.pesaregorg.v2ray_box.reason
import org.json.JSONObject

/** Starts the last connection without Flutter. */
private fun startLastConnection(context: Context) {
    val request = Storage.of(context).lastRequest
        ?: throw CoreException(Code.START_FAILED, "There is no previous connection to start")
    if (request.vpn && VpnService.prepare(context) != null) {
        throw CoreException(Code.PERMISSION_DENIED, "The VPN permission has not been granted")
    }
    try {
        V2rayBoxService.start(context)
    } catch (e: IllegalStateException) {
        throw CoreException(Code.START_FAILED, "Background start refused: ${e.reason()}")
    }
}

/** Turns the opt-in components on or off as `AndroidOptions` says. */
internal fun applyAndroidOptions(context: Context, options: JSONObject?) {
    fun enable(component: Class<*>, enabled: Boolean) = context.packageManager.setComponentEnabledSetting(
        ComponentName(context, component),
        if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DEFAULT,
        PackageManager.DONT_KILL_APP,
    )
    enable(BootReceiver::class.java, options?.optBoolean("startOnBoot") == true)
    enable(ToggleTileService::class.java, options?.optBoolean("quickSettingsTile") == true)
}

/** `AndroidOptions.startOnBoot`. */
internal class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        try {
            startLastConnection(context)
        } catch (e: CoreException) {
            VpnState.alert(e.code, e.message)
        }
    }
}

/** `AndroidOptions.quickSettingsTile`: toggles the last connection. */
internal class ToggleTileService : TileService() {
    private val listener = object : StateListener {
        override fun onStatus(status: Status) = refresh(status)
    }

    override fun onStartListening() {
        refresh(VpnState.status)
        VpnState.listeners += listener
    }

    override fun onStopListening() {
        VpnState.listeners -= listener
    }

    override fun onClick() {
        if (VpnState.status != Status.stopped) {
            V2rayBoxService.stop()
            return
        }
        try {
            startLastConnection(this)
        } catch (e: CoreException) {
            Log.i(TAG, "Tile: ${e.reason()}")
            openApp()
        }
    }

    private fun refresh(status: Status) {
        val tile = qsTile ?: return
        tile.state = if (status == Status.stopped) Tile.STATE_INACTIVE else Tile.STATE_ACTIVE
        tile.label = applicationInfo.loadLabel(packageManager)
        tile.updateTile()
    }

    /** Nothing to start yet, or the VPN permission is missing: the app has to take over. */
    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openApp() {
        val intent = packageManager.getLaunchIntentForPackage(packageName) ?: return
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
