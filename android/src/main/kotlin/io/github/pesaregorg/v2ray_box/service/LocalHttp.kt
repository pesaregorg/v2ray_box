package io.github.pesaregorg.v2ray_box.service

import io.github.pesaregorg.v2ray_box.StatsSpec
import java.io.IOException
import java.io.Reader
import java.net.InetSocketAddress
import java.net.Socket

/**
 * HTTP to the core's loopback endpoint over a plain socket: `HttpURLConnection`
 * refuses cleartext, even to loopback, unless the app opts in.
 */
internal object LocalHttp {
    private const val TIMEOUT_MS = 2000

    fun <T> request(spec: StatsSpec, method: String, path: String, read: (Reader) -> T): T =
        Socket().use { socket ->
            socket.connect(InetSocketAddress(spec.host, spec.port), TIMEOUT_MS)
            socket.soTimeout = TIMEOUT_MS
            // HTTP/1.0: the body is never chunked and ends with the connection.
            val request = buildString {
                append("$method $path HTTP/1.0\r\nHost: ${spec.host}:${spec.port}\r\n")
                spec.secret?.let { append("Authorization: Bearer $it\r\n") }
                append("\r\n")
            }
            socket.getOutputStream().write(request.toByteArray())
            val reader = socket.getInputStream().bufferedReader()
            val status = reader.readLine() ?: throw IOException("Empty response from $path")
            if (status.split(' ').getOrNull(1)?.startsWith("2") != true) throw IOException("$path: $status")
            while (!reader.readLine().isNullOrEmpty()) Unit
            read(reader)
        }
}
