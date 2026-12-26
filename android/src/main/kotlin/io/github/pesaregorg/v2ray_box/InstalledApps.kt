package io.github.pesaregorg.v2ray_box

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Base64
import java.io.ByteArrayOutputStream

/** The app list behind the per-app proxy settings. */
internal object InstalledApps {
    private const val ICON_PX = 96

    /** Apps with a launcher icon, or all of them when the app holds QUERY_ALL_PACKAGES. */
    fun list(context: Context): List<Map<String, Any>> {
        val manager = context.packageManager
        return manager.getInstalledApplications(0)
            .filter { it.packageName != context.packageName }
            .map {
                mapOf(
                    "package-name" to it.packageName,
                    "name" to it.loadLabel(manager).toString(),
                    "is-system-app" to (it.flags and ApplicationInfo.FLAG_SYSTEM != 0),
                )
            }
    }

    fun icon(context: Context, packageName: String): String? {
        val drawable = try {
            context.packageManager.getApplicationIcon(packageName)
        } catch (_: PackageManager.NameNotFoundException) {
            return null
        }
        val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, ICON_PX, ICON_PX)
        drawable.draw(Canvas(bitmap))
        val png = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return Base64.encodeToString(png.toByteArray(), Base64.NO_WRAP)
    }
}
