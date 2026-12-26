package io.github.pesaregorg.v2ray_box

/** Log tag of the whole plugin. `adb shell setprop log.tag.v2ray_box VERBOSE` shows each stats poll. */
internal const val TAG = "v2ray_box"

/** Names are the wire values. */
internal enum class Status { stopped, starting, started, stopping }

/** Names are the wire values. */
internal enum class Engine { xray, singbox }

/** Error codes of the method channel; the first five double as alert types. */
internal object Code {
    const val PERMISSION_DENIED = "permission_denied"
    const val CORE_MISSING = "core_missing"
    const val INVALID_CONFIG = "invalid_config"
    const val START_FAILED = "start_failed"
    const val UNSUPPORTED = "unsupported"
    const val BUSY = "busy"

    // Alerts only.
    const val CORE_CRASHED = "core_crashed"
    const val REVOKED = "revoked"
}

/** A failure that is reported to Dart as [code] and [message]. */
internal class CoreException(val code: String, message: String) : Exception(message)

internal fun Throwable.reason(): String = message?.takeIf { it.isNotBlank() } ?: javaClass.simpleName
