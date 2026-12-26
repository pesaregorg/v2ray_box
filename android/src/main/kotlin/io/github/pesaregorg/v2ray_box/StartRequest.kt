package io.github.pesaregorg.v2ray_box

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Dart's `StartRequest`. [json] is the wire form, which is also what gets stored. */
internal class StartRequest(val json: JSONObject) {
    val engine = Engine.valueOf(json.getString("engine"))
    val vpn = json.getString("mode") == "vpn"
    val name: String = json.optString("name")
    val config: String = json.getString("config")
    val bridgeConfig = json.stringOrNull("bridgeConfig")
    val tun = json.optJSONObject("tun")?.let(::TunSpec)
    val perAppMode: String = json.optJSONObject("perApp")?.optString("mode") ?: "off"
    val perAppPackages = json.optJSONObject("perApp")?.optJSONArray("packages").strings()
    val stats = json.optJSONObject("stats")?.let(::StatsSpec)
    val localPort = json.optJSONObject("localProxy")
        ?.let { ports -> listOf("mixedPort", "socksPort", "httpPort").map(ports::optInt).firstOrNull { it > 0 } }
        ?: 0
    val session: String = json.optString("session")

    /** The Xray config that owns the TUN device, or null when Xray is not needed. */
    val xrayConfig get() = if (engine == Engine.xray) config else bridgeConfig.takeIf { vpn }

    init {
        if (vpn && tun == null) throw JSONException("VPN mode needs a tun specification")
        if (vpn && engine == Engine.singbox && bridgeConfig == null) {
            throw JSONException("sing-box in VPN mode needs a bridge configuration")
        }
    }
}

internal class TunSpec(json: JSONObject) {
    val mtu = json.optInt("mtu", 1500)
    val address4: String = json.getString("address4")
    val address6 = json.stringOrNull("address6")
    val dnsServers = json.optJSONArray("dnsServers").strings()
    val bypassLan = json.optBoolean("bypassLan", true)
}

internal class StatsSpec(json: JSONObject) {
    val clash = json.getString("type") == "clash"
    val host: String
    val port: Int
    val secret = json.stringOrNull("secret")
    val outboundTags = json.optJSONArray("outboundTags").strings().toSet()

    init {
        val address = json.getString("address")
        host = address.substringBeforeLast(':').trim('[', ']')
        port = address.substringAfterLast(':').toIntOrNull()
            ?: throw JSONException("Invalid stats address: $address")
    }
}

internal fun JSONObject.stringOrNull(key: String): String? = if (isNull(key)) null else optString(key)

internal fun JSONArray?.strings(): List<String> =
    if (this == null) emptyList() else List(length()) { getString(it) }
