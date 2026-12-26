package io.github.pesaregorg.v2ray_box.service

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import io.github.pesaregorg.v2ray_box.data.VpnState

/** Reports a switch of the network under the tunnel (Wi-Fi to mobile and so on). */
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
        // A default-network callback is no use here: the owner of a VPN is told
        // about its own tunnel, even when it is excluded from it. A request
        // built this way never matches a VPN.
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        if (Build.VERSION.SDK_INT >= 31) {
            connectivity.registerBestMatchingNetworkCallback(request, callback, VpnState.main)
        } else {
            connectivity.requestNetwork(request, callback)
        }
    }

    fun stop() = connectivity.unregisterNetworkCallback(callback)
}
