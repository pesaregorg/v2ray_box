package io.github.pesaregorg.v2ray_box.service

import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.StartRequest
import io.github.pesaregorg.v2ray_box.TAG
import io.github.pesaregorg.v2ray_box.TunSpec
import io.github.pesaregorg.v2ray_box.data.Logs

/** Creates the VPN interface described by the request's `TunSpec` and `PerAppSpec`. */
internal object Tunnel {
    /** Private and other non-global IPv4 ranges, kept outside the tunnel by `bypassLan`. */
    private val LAN = listOf(
        "10.0.0.0/8", "127.0.0.0/8", "169.254.0.0/16", "172.16.0.0/12",
        "192.168.0.0/16", "224.0.0.0/4", "240.0.0.0/4",
    )

    fun establish(service: VpnService, request: StartRequest): ParcelFileDescriptor {
        val tun = request.tun!!
        val builder = service.Builder()
            .setSession(request.name.ifEmpty { service.applicationInfo.loadLabel(service.packageManager).toString() })
            .setMtu(tun.mtu)
        try {
            addRoutes(builder, tun)
        } catch (e: IllegalArgumentException) {
            throw CoreException(Code.INVALID_CONFIG, "Bad tunnel address: ${e.message}")
        }
        addApps(builder, request, service.packageName)
        launchIntent(service)?.let(builder::setConfigureIntent)
        // The underlying network is left unset: Android then follows the default one.
        if (Build.VERSION.SDK_INT >= 29) builder.setMetered(false)
        return builder.establish() ?: throw CoreException(
            Code.PERMISSION_DENIED,
            "The VPN permission was revoked",
        )
    }

    private fun addRoutes(builder: VpnService.Builder, tun: TunSpec) {
        val (address4, prefix4) = splitCidr(tun.address4)
        builder.addAddress(address4, prefix4)
        val routes = if (tun.bypassLan) subtract("0.0.0.0/0", LAN) else listOf("0.0.0.0/0")
        for (route in routes) splitCidr(route).let { (address, prefix) -> builder.addRoute(address, prefix) }

        // Without an IPv6 address Android blocks IPv6, so nothing leaks around the tunnel.
        if (tun.address6 != null) {
            val (address6, prefix6) = splitCidr(tun.address6)
            builder.addAddress(address6, prefix6)
            // 2000::/3 is all global unicast space.
            if (tun.bypassLan) builder.addRoute("2000::", 3) else builder.addRoute("::", 0)
        }

        for (server in tun.dnsServers) {
            val v6 = ':' in server
            if (v6 && tun.address6 == null) continue
            builder.addDnsServer(server)
            // A DNS server in a private range would otherwise bypass the tunnel.
            if (tun.bypassLan) builder.addRoute(server, if (v6) 128 else 32)
        }
    }

    /**
     * The app itself always stays outside the tunnel: the cores run under its
     * UID and their traffic must not loop back.
     */
    private fun addApps(builder: VpnService.Builder, request: StartRequest, self: String) {
        val add: (String) -> Unit = if (request.perAppMode == "include") {
            { builder.addAllowedApplication(it) }
        } else {
            { builder.addDisallowedApplication(it) }
        }
        val listed = if (request.perAppMode == "off") emptyList() else request.perAppPackages - self
        val added = listed.count { name ->
            try {
                add(name)
                true
            } catch (_: PackageManager.NameNotFoundException) {
                false.also { Log.i(TAG, "Per-app list: $name is not installed") }
            }
        }
        if (request.perAppMode != "include") {
            builder.addDisallowedApplication(self)
        } else if (added == 0) {
            Logs.add("No app of the include list is installed; all apps use the tunnel")
            builder.addDisallowedApplication(self)
        }
    }
}

internal fun splitCidr(cidr: String): Pair<String, Int> {
    val prefix = cidr.substringAfter('/', "").toIntOrNull() ?: throw IllegalArgumentException(cidr)
    return cidr.substringBefore('/') to prefix
}

/** The IPv4 CIDR blocks that cover [range] except for [holes]. */
internal fun subtract(range: String, holes: List<String>): List<String> {
    fun parse(cidr: String) = splitCidr(cidr).let { (address, prefix) ->
        address.split('.').fold(0L) { value, part -> value shl 8 or part.toLong() } to prefix
    }

    fun covers(outer: Pair<Long, Int>, inner: Pair<Long, Int>) =
        outer.second <= inner.second && (outer.first xor inner.first) shr (32 - outer.second) == 0L

    val excluded = holes.map(::parse)

    fun split(block: Pair<Long, Int>): List<Pair<Long, Int>> {
        if (excluded.any { covers(it, block) }) return emptyList()
        if (excluded.none { covers(block, it) }) return listOf(block)
        val prefix = block.second + 1
        return split(block.first to prefix) + split((block.first or (1L shl (32 - prefix))) to prefix)
    }
    return split(parse(range)).map { (address, prefix) ->
        listOf(24, 16, 8, 0).joinToString(".") { (address shr it and 0xff).toString() } + "/$prefix"
    }
}
