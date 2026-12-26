package io.github.pesaregorg.v2ray_box.core

import android.content.Context
import android.os.Build
import io.github.pesaregorg.v2ray_box.Code
import io.github.pesaregorg.v2ray_box.CoreException
import io.github.pesaregorg.v2ray_box.data.Storage
import java.io.File
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.TimeUnit

/** A running `libsingbox.so`: the sing-box executable, which reads its config from stdin. */
internal class SingboxProcess private constructor(
    private val process: Process,
    config: String,
    private val onLine: (String) -> Unit,
    private val onExit: (SingboxProcess) -> Unit,
) {
    private val output = ArrayDeque<String>()

    @Volatile
    private var stopping = false

    @Volatile
    private var exited = false

    init {
        Thread({ feed(process, config) }, "sing-box-config").start()
        Thread({
            try {
                process.inputStream.bufferedReader().forEachLine { line ->
                    synchronized(output) {
                        if (output.size == 20) output.removeFirst()
                        output.addLast(line)
                    }
                    onLine(line)
                }
            } catch (_: IOException) {
                // The stream closes when the process is destroyed.
            }
            process.waitFor()
            exited = true
            if (!stopping) onExit(this)
        }, "sing-box-log").start()
    }

    /** Why the process ended. */
    val failure: String
        get() = synchronized(output) {
            output.lastOrNull { it.startsWith("FATAL") || it.startsWith("panic:") }
                ?.substringAfter("] ")?.trim()
                ?: "sing-box ended with exit code ${process.exitValue()}"
        }

    /** Blocks until [port] accepts connections. Throws when the core exits first. */
    fun awaitPort(port: Int, cancelled: () -> Boolean = { false }) {
        val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(15)
        while (!cancelled()) {
            if (exited) throw CoreException(classify(failure), failure)
            if (port == 0 && synchronized(output) { output.any { "sing-box started" in it } }) return
            if (port != 0 && accepts(port)) return
            if (System.nanoTime() > deadline) {
                throw CoreException(Code.START_FAILED, "sing-box did not open port $port in time")
            }
            Thread.sleep(50)
        }
    }

    fun stop() {
        stopping = true
        process.destroy()
        for (attempt in 1..40) {
            if (exited) return
            Thread.sleep(50)
        }
        if (Build.VERSION.SDK_INT >= 26) process.destroyForcibly()
    }

    companion object {
        fun binary(context: Context): File? =
            File(context.applicationInfo.nativeLibraryDir, "libsingbox.so").takeIf { it.canExecute() }

        @Volatile
        private var cachedVersion: String? = null

        fun version(context: Context): String? {
            if (binary(context) == null) return null
            return cachedVersion ?: execute(context, listOf("version"), "").second
                .lineSequence().firstOrNull()?.removePrefix("sing-box version ")?.trim()
                .also { cachedVersion = it }
        }

        /** Returns the core's complaint, or an empty string. */
        fun check(context: Context, config: String): String {
            val (exitCode, output) = execute(context, withStdin(context, "check"), config)
            if (exitCode == 0) return ""
            return output.trim().lineSequence().last().substringAfter("] ").ifEmpty { "sing-box check failed" }
        }

        fun start(
            context: Context,
            config: String,
            onLine: (String) -> Unit = {},
            onExit: (SingboxProcess) -> Unit = {},
        ): SingboxProcess {
            return SingboxProcess(spawn(context, withStdin(context, "run")), config, onLine, onExit)
        }

        private fun withStdin(context: Context, command: String) =
            listOf(command, "-c", "stdin", "-D", Storage.of(context).singboxDir.path, "--disable-color")

        private fun execute(context: Context, arguments: List<String>, input: String): Pair<Int, String> {
            val process = spawn(context, arguments)
            Thread({ feed(process, input) }, "sing-box-config").start()
            val output = process.inputStream.bufferedReader().readText()
            return process.waitFor() to output
        }

        private fun spawn(context: Context, arguments: List<String>): Process {
            val binary = binary(context) ?: throw CoreException(
                Code.CORE_MISSING,
                "sing-box is not bundled with this app for this device: add libsingbox.so to jniLibs " +
                    "(scripts/android/build_android_libsingbox.sh) and set useLegacyPackaging = true",
            )
            return ProcessBuilder(listOf(binary.path) + arguments)
                .directory(Storage.of(context).singboxDir)
                .redirectErrorStream(true)
                .apply {
                    environment()["HOME"] = Storage.of(context).singboxDir.path
                    environment()["TMPDIR"] = context.cacheDir.path
                }
                .start()
        }

        private fun feed(process: Process, input: String) {
            try {
                process.outputStream.use { it.write(input.toByteArray()) }
            } catch (_: IOException) {
                // The process ended early; its output says why.
            }
        }

        private fun accepts(port: Int): Boolean = try {
            Socket().use { it.connect(InetSocketAddress("127.0.0.1", port), 200) }
            true
        } catch (_: IOException) {
            false
        }

        private fun classify(failure: String) =
            if ("start service" in failure) Code.START_FAILED else Code.INVALID_CONFIG
    }
}
