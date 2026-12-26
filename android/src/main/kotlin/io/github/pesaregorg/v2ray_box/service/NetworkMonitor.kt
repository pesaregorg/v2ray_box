package io.github.pesaregorg.v2ray_box.service

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network

/**
 * Reports a switch of the default network (Wi-Fi to mobile and so on). The app
 * is excluded from its own tunnel, so its default network is the real one.
 */
internal class NetworkMonitor(context: Context, private val onChanged: (Network) -> Unit) {
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private var current: Network? = connectivity.activeNetwork

    // Link properties follow every onAvailable, and carry the DNS servers.
    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onLinkPropertiesChanged(network: Network, properties: LinkProperties) {
            if (network == current) return
            current = network
            onChanged(network)
        }
    }

    init {
        connectivity.registerDefaultNetworkCallback(callback)
    }

    fun stop() = connectivity.unregisterNetworkCallback(callback)
}
