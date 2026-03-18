package com.example.nibiru

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.net.wifi.WifiManager
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

class MainActivity : FlutterActivity() {
    private val serviceUuid: UUID = UUID.fromString("73bb8f3d-9f3f-4c15-9c2e-fc3d41926d8a")
    private val executor = Executors.newCachedThreadPool()
    private val discoveredDevices = mutableMapOf<String, BluetoothDevice>()
    private lateinit var methodChannel: MethodChannel
    private lateinit var networkChannel: MethodChannel
    private var serverSocket: BluetoothServerSocket? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var selfPeerId: String = "unknown"
    private var selfAlias: String = "GlyphMesh"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "glyphmesh/ble")
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "initializeNode" -> {
                    selfPeerId = call.argument<String>("peerId") ?: selfPeerId
                    selfAlias = call.argument<String>("alias") ?: selfAlias
                    startServer()
                    result.success(null)
                }
                "scanPeers" -> result.success(scanPeers())
                "connectPeer" -> {
                    val peerId = call.argument<String>("peerId")
                    if (peerId == null) {
                        result.error("bad_args", "peerId is required", null)
                    } else {
                        try {
                            result.success(connectPeer(peerId))
                        } catch (error: Exception) {
                            result.error("connect_failed", error.message, null)
                        }
                    }
                }
                "syncWithPeer" -> {
                    val peerId = call.argument<String>("peerId")
                    val request = call.argument<Map<String, Any?>>("request")
                    if (peerId == null || request == null) {
                        result.error("bad_args", "peerId and request are required", null)
                    } else {
                        try {
                            result.success(syncWithPeer(peerId, JSONObject(request)))
                        } catch (error: Exception) {
                            result.error("sync_failed", error.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        networkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "glyphmesh/network")
        networkChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquireMulticastLock" -> {
                    try {
                        acquireMulticastLock()
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("multicast_failed", error.message, null)
                    }
                }
                "releaseMulticastLock" -> {
                    releaseMulticastLock()
                    result.success(null)
                }
                "isEmulator" -> result.success(isProbablyEmulator())
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        serverSocket?.close()
        releaseMulticastLock()
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun scanPeers(): List<Map<String, Any>> {
        val now = System.currentTimeMillis()
        val peers = mutableListOf<Map<String, Any>>()
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter = manager.adapter ?: return peers

        if (!hasBluetoothAccess()) {
            return peers
        }

        discoveredDevices.clear()
        for (device in adapter.bondedDevices.orEmpty().take(12)) {
            val alias = if (device.name.isNullOrBlank()) "Mesh Peer" else device.name
            val peerId = compactPeerId(device.address ?: alias)
            discoveredDevices[peerId] = device
            peers.add(
                mapOf(
                    "peerId" to peerId,
                    "alias" to alias,
                    "lastSeen" to now,
                    "address" to (device.address ?: "")
                )
            )
        }

        return peers
    }

    private fun connectPeer(peerId: String): Map<String, Any?> {
        val device = discoveredDevices[peerId]
            ?: throw IllegalStateException("Peer $peerId is not available")
        val socket = openSocket(device)
        return socket.use { activeSocket ->
            val reader = BufferedReader(InputStreamReader(activeSocket.inputStream))
            val writer = BufferedWriter(OutputStreamWriter(activeSocket.outputStream))
            writeJsonLine(
                writer,
                JSONObject(
                    mapOf(
                        "type" to "HANDSHAKE",
                        "peerId" to selfPeerId,
                        "alias" to selfAlias,
                        "transport" to "bluetooth"
                    )
                )
            )
            val responseLine = reader.readLine() ?: throw IllegalStateException("No handshake response")
            jsonToMap(JSONObject(responseLine))
        }
    }

    private fun syncWithPeer(peerId: String, request: JSONObject): Map<String, Any?> {
        val device = discoveredDevices[peerId]
            ?: throw IllegalStateException("Peer $peerId is not available")
        val socket = openSocket(device)
        return socket.use { activeSocket ->
            val reader = BufferedReader(InputStreamReader(activeSocket.inputStream))
            val writer = BufferedWriter(OutputStreamWriter(activeSocket.outputStream))

            writeJsonLine(
                writer,
                JSONObject(
                    mapOf(
                        "type" to "HANDSHAKE",
                        "peerId" to selfPeerId,
                        "alias" to selfAlias,
                        "transport" to "bluetooth"
                    )
                )
            )
            reader.readLine() ?: throw IllegalStateException("No handshake ack from peer")

            val payload = JSONObject(request.toString())
            payload.put("type", "SYNC_REQUEST")
            writeJsonLine(writer, payload)
            val responseLine = reader.readLine() ?: throw IllegalStateException("No sync response from peer")
            jsonToMap(JSONObject(responseLine))
        }
    }

    private fun openSocket(device: BluetoothDevice): BluetoothSocket {
        if (!hasBluetoothAccess()) {
            throw IllegalStateException("Bluetooth permissions are missing")
        }
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        manager.adapter?.cancelDiscovery()
        val socket = device.createRfcommSocketToServiceRecord(serviceUuid)
        socket.connect()
        return socket
    }

    private fun startServer() {
        if (serverSocket != null) {
            return
        }
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter = manager.adapter ?: return
        if (!hasBluetoothAccess()) {
            return
        }

        serverSocket = adapter.listenUsingRfcommWithServiceRecord("GlyphMesh", serviceUuid)
        executor.execute {
            while (!executor.isShutdown) {
                try {
                    val client = serverSocket?.accept() ?: break
                    executor.execute { handleClient(client) }
                } catch (_: Exception) {
                    break
                }
            }
        }
    }

    private fun handleClient(socket: BluetoothSocket) {
        socket.use { activeSocket ->
            val reader = BufferedReader(InputStreamReader(activeSocket.inputStream))
            val writer = BufferedWriter(OutputStreamWriter(activeSocket.outputStream))

            while (true) {
                val line = reader.readLine() ?: break
                val message = JSONObject(line)
                when (message.optString("type")) {
                    "HANDSHAKE" -> {
                        writeJsonLine(
                            writer,
                            JSONObject(
                                mapOf(
                                    "type" to "HANDSHAKE_ACK",
                                    "peerId" to selfPeerId,
                                    "alias" to selfAlias,
                                    "transport" to "bluetooth"
                                )
                            )
                        )
                    }
                    "SYNC_REQUEST" -> {
                        val response = invokeFlutterSyncRequest(message)
                        writeJsonLine(writer, response)
                    }
                }
            }
        }
    }

    private fun invokeFlutterSyncRequest(request: JSONObject): JSONObject {
        val latch = CountDownLatch(1)
        val resultRef = AtomicReference<Any?>()
        val errorRef = AtomicReference<String?>()

        runOnUiThread {
            methodChannel.invokeMethod(
                "handleBleSyncRequest",
                mapOf("request" to jsonToMap(request)),
                object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        resultRef.set(result)
                        latch.countDown()
                    }

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        errorRef.set(errorMessage ?: errorCode)
                        latch.countDown()
                    }

                    override fun notImplemented() {
                        errorRef.set("Flutter sync handler not implemented")
                        latch.countDown()
                    }
                }
            )
        }

        latch.await(20, TimeUnit.SECONDS)
        errorRef.get()?.let { throw IllegalStateException(it) }
        @Suppress("UNCHECKED_CAST")
        return JSONObject(resultRef.get() as Map<String, Any?>)
    }

    private fun writeJsonLine(writer: BufferedWriter, json: JSONObject) {
        writer.write(json.toString())
        writer.newLine()
        writer.flush()
    }

    private fun compactPeerId(value: String): String {
        val filtered = value.filter { it.isLetterOrDigit() }
        return filtered.takeLast(8).ifBlank { "PEER0001" }
    }

    private fun acquireMulticastLock() {
        val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            ?: throw IllegalStateException("WifiManager unavailable")
        if (multicastLock?.isHeld == true) {
            return
        }
        multicastLock = wifiManager.createMulticastLock("glyphmesh-multicast").apply {
            setReferenceCounted(true)
            acquire()
        }
    }

    private fun releaseMulticastLock() {
        multicastLock?.let { lock ->
            if (lock.isHeld) {
                lock.release()
            }
        }
        multicastLock = null
    }

    private fun hasBluetoothAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            checkSelfPermission(android.Manifest.permission.BLUETOOTH_SCAN) ==
                PackageManager.PERMISSION_GRANTED &&
                checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            BluetoothAdapter.getDefaultAdapter() != null
        }
    }

    private fun isProbablyEmulator(): Boolean {
        return Build.FINGERPRINT.startsWith("generic") ||
            Build.FINGERPRINT.contains("emulator", ignoreCase = true) ||
            Build.MODEL.contains("Emulator", ignoreCase = true) ||
            Build.MODEL.contains("Android SDK built for", ignoreCase = true) ||
            Build.MANUFACTURER.contains("Genymotion", ignoreCase = true) ||
            Build.PRODUCT.contains("sdk", ignoreCase = true) ||
            Build.HARDWARE.contains("goldfish", ignoreCase = true) ||
            Build.HARDWARE.contains("ranchu", ignoreCase = true)
    }

    private fun jsonToMap(json: JSONObject): Map<String, Any?> {
        val keys = json.keys()
        val map = mutableMapOf<String, Any?>()
        while (keys.hasNext()) {
            val key = keys.next()
            val value = json.get(key)
            map[key] = when (value) {
                is JSONObject -> jsonToMap(value)
                is JSONArray -> jsonToList(value)
                JSONObject.NULL -> null
                else -> value
            }
        }
        return map
    }

    private fun jsonToList(array: JSONArray): List<Any?> {
        val list = mutableListOf<Any?>()
        for (index in 0 until array.length()) {
            val value = array.get(index)
            list.add(
                when (value) {
                    is JSONObject -> jsonToMap(value)
                    is JSONArray -> jsonToList(value)
                    JSONObject.NULL -> null
                    else -> value
                }
            )
        }
        return list
    }
}
