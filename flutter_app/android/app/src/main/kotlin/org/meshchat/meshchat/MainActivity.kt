package org.meshchat.meshchat

import android.Manifest
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.*
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.net.wifi.p2p.*
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.DataOutputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity: FlutterActivity() {
    private val voice by lazy { VoiceAudio(this) }
    private val main = Handler(Looper.getMainLooper())
    private val pool = Executors.newCachedThreadPool()
    private var sink: EventChannel.EventSink? = null
    private var permissionResult: MethodChannel.Result? = null
    private var pendingOperation: (() -> Unit)? = null
    private val bt by lazy { (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter }
    private val p2p by lazy { getSystemService(WIFI_P2P_SERVICE) as? WifiP2pManager }
    private var channel: WifiP2pManager.Channel? = null
    private var server: BluetoothServerSocket? = null
    private val sockets = ConcurrentHashMap<String, BluetoothSocket>()
    private var multicast: WifiManager.MulticastLock? = null
    private val serviceId = UUID.fromString("2c4ebc8e-a6d9-4d83-84d2-73f6cbcb91b7")
    private var scanning = false
    private val scanCallback = object: ScanCallback() {
        override fun onScanResult(type: Int, r: ScanResult) {
            emit(mapOf("type" to "device", "mode" to "BLE", "address" to r.device.address, "name" to (r.scanRecord?.deviceName ?: "Unnamed BLE device"), "rssi" to r.rssi))
        }
        override fun onScanFailed(code: Int) { emit(mapOf("type" to "error", "message" to "BLE scan failed ($code). Check Bluetooth and permissions.")) }
    }
    private val receiver = object: BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            val permission = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.NEARBY_WIFI_DEVICES else Manifest.permission.ACCESS_FINE_LOCATION
            if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) return
            try {
            if (i.action == WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION) {
                channel?.let { ch -> p2p?.requestPeers(ch) { list -> list.deviceList.forEach { d -> emit(mapOf("type" to "device", "mode" to "Wi-Fi Direct", "name" to d.deviceName, "address" to d.deviceAddress)) } } }
            }
            if (i.action == WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION) {
                channel?.let { ch -> p2p?.requestConnectionInfo(ch) { info ->
                    val address = info.groupOwnerAddress?.hostAddress
                    if (info.groupFormed && address != null) emit(mapOf("type" to "p2pReady", "owner" to info.isGroupOwner, "address" to address))
                } }
            }
            } catch (_: SecurityException) {
                emit(mapOf("type" to "error", "message" to "Wi-Fi Direct permission changed. Grant access in Radio and retry; LAN remains available."))
            }
        }
    }
    private fun emit(e: Map<String, Any?>) { main.post { sink?.success(e) } }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        // Discard only audio scratch files left by a previously killed process.
        cacheDir.listFiles()?.filter { it.name.startsWith("voice-record-") || it.name.startsWith("voice-play-") }?.forEach { it.delete() }
        MethodChannel(engine.dartExecutor.binaryMessenger, "meshchat/voice").setMethodCallHandler(voice::handle)
        channel = try { p2p?.initialize(this, Looper.getMainLooper(), null) } catch (_: Exception) { null }
        val filter = IntentFilter().apply { addAction(WifiP2pManager.WIFI_P2P_PEERS_CHANGED_ACTION); addAction(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED) else registerReceiver(receiver, filter)
        EventChannel(engine.dartExecutor.binaryMessenger, "meshchat/radio-events").setStreamHandler(object: EventChannel.StreamHandler {
            override fun onListen(args: Any?, events: EventChannel.EventSink) { sink = events }
            override fun onCancel(args: Any?) { sink = null }
        })
        MethodChannel(engine.dartExecutor.binaryMessenger, "meshchat/radio").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "settings" -> { startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS)); result.success(null) }
                    "multicast" -> {
                        if (multicast == null) { multicast = (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager).createMulticastLock("MeshChat discovery").apply { setReferenceCounted(false); acquire() } }
                        result.success(null)
                    }
                    "bleScan", "btListen", "btPeers", "btConnect", "p2pDiscover", "p2pConnect", "p2pCreate", "bleConnect" -> {
                        permissions(call.method, result) {
                            when (call.method) {
                                "bleScan" -> { requireBt(); scanning = true; bt.bluetoothLeScanner.startScan(scanCallback); main.postDelayed({ stopScan() }, 12000); result.success(null) }
                                "bleConnect" -> {
                                    requireBt()
                                    bt.getRemoteDevice(call.argument<String>("address")).connectGatt(this, false, object: BluetoothGattCallback() {
                                        override fun onConnectionStateChange(g: BluetoothGatt, status: Int, state: Int) {
                                            emit(mapOf("type" to "bleState", "message" to if (state == BluetoothProfile.STATE_CONNECTED) "BLE radio connected; use Bluetooth peer transport for MeshChat data." else "BLE disconnected"))
                                            if (state != BluetoothProfile.STATE_CONNECTED) g.close() else main.postDelayed({ g.disconnect(); g.close() }, 5000)
                                        }
                                    }); result.success(null)
                                }
                                "btPeers" -> { requireBt(); result.success(bt.bondedDevices.map { mapOf("name" to (it.name ?: "Paired phone"), "address" to it.address, "mode" to "Bluetooth") }) }
                                "btListen" -> {
                                    requireBt()
                                    if (server == null) {
                                        server = bt.listenUsingRfcommWithServiceRecord("MeshChat", serviceId)
                                        pool.execute { try { while (server != null) { val socket = server?.accept() ?: break; attach(socket) } } catch (_: Exception) {} }
                                    }
                                    startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120)); result.success(null)
                                }
                                "btConnect" -> {
                                    requireBt(); val address = call.argument<String>("address")!!
                                    pool.execute { try { bt.cancelDiscovery(); val socket = bt.getRemoteDevice(address).createRfcommSocketToServiceRecord(serviceId); socket.connect(); attach(socket); main.post { result.success(null) } } catch (_: Exception) { main.post { result.error("BLUETOOTH", "Pair phones in Android settings and start listening on recipient.", null) } } }
                                }
                                "p2pDiscover" -> p2pAction(result) { m, ch, listener -> m.discoverPeers(ch, listener) }
                                "p2pCreate" -> p2pAction(result) { m, ch, listener -> m.createGroup(ch, listener) }
                                "p2pConnect" -> p2pAction(result) { m, ch, listener -> m.connect(ch, WifiP2pConfig().apply { deviceAddress = call.argument<String>("address")!! }, listener) }
                            }
                        }
                    }
                    "btSend" -> {
                        val socket = sockets[call.argument<String>("link")] ?: throw IllegalStateException("Bluetooth disconnected")
                        val bytes = call.argument<String>("frame")!!.toByteArray(Charsets.UTF_8); require(bytes.size <= 140000)
                        pool.execute { try { synchronized(socket) { val out = DataOutputStream(socket.outputStream); out.writeInt(bytes.size); out.write(bytes); out.flush() }; main.post { result.success(null) } } catch (_: Exception) { main.post { result.error("SEND", "Bluetooth interrupted", null) } } }
                    }
                    "stop" -> { stopRadios(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (_: SecurityException) { result.error("PERMISSION", "Permission denied. Enable access in Android app settings.", null) }
            catch (e: Exception) { result.error("RADIO", e.message ?: "Radio unavailable", null) }
        }
    }
    private fun requireBt() { if (bt == null || !bt.isEnabled) throw IllegalStateException("Enable Bluetooth in Android settings first") }
    private fun permissions(operation: String, result: MethodChannel.Result, action: () -> Unit) {
        val required = RadioPermissionPolicy.required(operation, Build.VERSION.SDK_INT)
        val granted = required.filter { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }.toSet()
        val missing = RadioPermissionPolicy.missing(operation, Build.VERSION.SDK_INT, granted)
        if (missing.isEmpty()) { action(); return }
        if (permissionResult != null) { result.error("BUSY", "Finish current permission request first", null); return }
        permissionResult = result; pendingOperation = action; requestPermissions(missing.toTypedArray(), 404)
    }
    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == 405) { voice.permissionResult(grants); return }
        if (code != 404) return
        val result = permissionResult; val operation = pendingOperation; permissionResult = null; pendingOperation = null
        if (grants.isNotEmpty() && grants.all { it == PackageManager.PERMISSION_GRANTED }) {
            try { operation?.invoke() } catch (e: Exception) { result?.error("RADIO", e.message, null) }
        } else result?.error("PERMISSION", "Permission denied. LAN messaging remains available; grant radio access in Android settings to retry.", null)
    }
    private fun p2pAction(result: MethodChannel.Result, action: (WifiP2pManager, WifiP2pManager.Channel, WifiP2pManager.ActionListener) -> Unit) {
        val manager = p2p; val ch = channel
        if (manager == null || ch == null || !packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI_DIRECT)) { result.error("UNSUPPORTED", "Wi-Fi Direct unsupported. Use hotspot / LAN.", null); return }
        action(manager, ch, object: WifiP2pManager.ActionListener {
            override fun onSuccess() { result.success(null) }
            override fun onFailure(reason: Int) { result.error("P2P", "Wi-Fi Direct failed ($reason). Enable Wi-Fi and Location; retry or use hotspot.", null) }
        })
    }
    private fun attach(socket: BluetoothSocket) {
        val id = socket.remoteDevice.address
        sockets.put(id, socket)?.close(); emit(mapOf("type" to "btConnected", "link" to id))
        pool.execute {
            try {
                val input = DataInputStream(socket.inputStream)
                while (socket.isConnected) {
                    val length = input.readInt(); require(length in 1..140000)
                    val bytes = ByteArray(length); input.readFully(bytes)
                    emit(mapOf("type" to "data", "link" to id, "frame" to String(bytes, Charsets.UTF_8)))
                }
            } catch (_: Exception) {} finally { if (sockets[id] === socket) sockets.remove(id); socket.close(); emit(mapOf("type" to "btDisconnected", "link" to id)) }
        }
    }
    private fun stopScan() {
        if (!scanning) return
        try {
            if (Build.VERSION.SDK_INT < 31 || checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED) {
                bt?.bluetoothLeScanner?.stopScan(scanCallback)
            }
        } catch (_: SecurityException) {
            // Permission may change between the check and the cleanup call.
        } catch (_: IllegalStateException) {
            // The user may have disabled Bluetooth while the scan was active.
        } finally {
            scanning = false
        }
    }
    private fun stopRadios() {
        stopScan(); try { server?.close() } catch (_: Exception) {}; server = null
        sockets.values.forEach { try { it.close() } catch (_: Exception) {} }; sockets.clear()
        channel?.let { ch -> try { p2p?.removeGroup(ch, null) } catch (_: Exception) {} }
        if (multicast?.isHeld == true) multicast?.release(); multicast = null
    }
    override fun onStop() { voice.release(); super.onStop() }
    override fun onDestroy() { voice.release(); stopRadios(); try { unregisterReceiver(receiver) } catch (_: Exception) {}; super.onDestroy() }
}

