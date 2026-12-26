package io.github.pesaregorg.v2ray_box.service

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.PowerManager
import android.text.format.Formatter
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import io.github.pesaregorg.v2ray_box.R
import io.github.pesaregorg.v2ray_box.data.Storage
import io.github.pesaregorg.v2ray_box.stringOrNull

/** The foreground notification, styled by Dart's `NotificationOptions`. */
internal class ServiceNotification(private val service: Service) {
    private val manager = service.getSystemService(NotificationManager::class.java)
    private val power = service.getSystemService(PowerManager::class.java)
    private var profile = ""

    private val options get() = Storage.of(service).setup.optJSONObject("notification")

    /** Turns the service into a foreground service. */
    fun show(profile: String, vpn: Boolean) {
        this.profile = profile
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    service.getString(R.string.v2ray_box_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { setShowBadge(false) },
            )
        }
        val type = when {
            Build.VERSION.SDK_INT < 34 -> 0
            vpn -> ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED
            else -> ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
        }
        ServiceCompat.startForeground(service, ID, build(service.getString(R.string.v2ray_box_connecting)), type)
    }

    fun connected() = manager.notify(ID, build(service.getString(R.string.v2ray_box_connected)))

    fun speed(up: Long, down: Long) {
        if (options?.optBoolean("showSpeed", true) == false || !power.isInteractive) return
        fun format(bytes: Long) = Formatter.formatShortFileSize(service, bytes)
        manager.notify(ID, build("↑ ${format(up)}/s   ↓ ${format(down)}/s"))
    }

    fun hide() = ServiceCompat.stopForeground(service, ServiceCompat.STOP_FOREGROUND_REMOVE)

    private fun build(text: String): Notification {
        val title = options?.stringOrNull("title")
            ?: profile.ifEmpty { service.applicationInfo.loadLabel(service.packageManager).toString() }
        val stop = PendingIntent.getService(
            service,
            0,
            Intent(service, V2rayBoxService::class.java).setAction(V2rayBoxService.ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(service, CHANNEL)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(icon())
            .setContentIntent(launchIntent(service))
            .addAction(0, options?.stringOrNull("stopButtonText") ?: service.getString(R.string.v2ray_box_stop), stop)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .build()
    }

    @SuppressLint("DiscouragedApi") // The name comes from the app at runtime.
    private fun icon(): Int {
        val name = options?.stringOrNull("iconName")
        return sequenceOf("drawable", "mipmap")
            .map { if (name == null) 0 else service.resources.getIdentifier(name, it, service.packageName) }
            .firstOrNull { it != 0 }
            ?: service.applicationInfo.icon.takeIf { it != 0 }
            ?: R.drawable.v2ray_box_tile
    }

    private companion object {
        const val CHANNEL = "v2ray_box_service"
        const val ID = 0x7632
    }
}

/** Opens the app. */
internal fun launchIntent(context: Context): PendingIntent? =
    context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
        PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE)
    }
