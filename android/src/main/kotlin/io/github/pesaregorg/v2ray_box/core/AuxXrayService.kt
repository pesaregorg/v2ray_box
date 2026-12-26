package io.github.pesaregorg.v2ray_box.core

import android.app.Service
import android.content.Intent
import android.os.IBinder
import android.os.ParcelFileDescriptor
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException

/** Hosts the auxiliary Xray instance in its own process; see `CONTRACT.md` 4.3. */
internal class AuxXrayService : Service() {
    private val binder = object : IAuxXray.Stub() {
        override fun run(config: ParcelFileDescriptor): String? = answer {
            XrayCore.stop()
            XrayCore.run(this@AuxXrayService, config.readText())
        }

        override fun test(config: ParcelFileDescriptor): String? = answer {
            val error = XrayCore.test(config.readText())
            if (error.isNotEmpty()) throw CoreException(Code.INVALID_CONFIG, error)
        }

        override fun stop() = XrayCore.stop()
    }

    override fun onBind(intent: Intent): IBinder = binder

    /** Also called when the app's main process dies. */
    override fun onUnbind(intent: Intent): Boolean {
        XrayCore.stop()
        return false
    }

    private fun answer(block: () -> Unit): String? = try {
        block()
        null
    } catch (e: CoreException) {
        "${e.code}\n${e.message}"
    }

    private fun ParcelFileDescriptor.readText() =
        ParcelFileDescriptor.AutoCloseInputStream(this).bufferedReader().use { it.readText() }
}
