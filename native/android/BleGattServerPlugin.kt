package com.tienlen.bluetooth

import android.annotation.SuppressLint
import android.bluetooth.*
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Native Android BLE GATT Server + Advertiser hỗ trợ tối đa 3 Client (tổng 4 người chơi).
 * Kết nối với Flutter qua:
 *  - MethodChannel: "tien_len_bluetooth/gatt_server"
 *  - EventChannel:  "tien_len_bluetooth/gatt_events"
 */
class BleGattServerPlugin(
    private val context: Context,
    messenger: BinaryMessenger
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }

    private val methodChannel = MethodChannel(messenger, "tien_len_bluetooth/gatt_server")
    private val eventChannel = EventChannel(messenger, "tien_len_bluetooth/gatt_events")
    private val mainHandler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null
    private var bluetoothManager: BluetoothManager? = null
    private var gattServer: BluetoothGattServer? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private var txCharacteristic: BluetoothGattCharacteristic? = null

    private var serviceUuid: UUID? = null
    private var rxUuid: UUID? = null
    private var txUuid: UUID? = null
    private var maxClients: Int = 3

    private val connectedPeers = ConcurrentHashMap<String, BluetoothDevice>()

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startServer" -> {
                val sUuid = call.argument<String>("serviceUuid")
                val rUuid = call.argument<String>("rxCharUuid")
                val tUuid = call.argument<String>("txCharUuid")
                val roomName = call.argument<String>("roomName") ?: "TLMN-Room"
                maxClients = call.argument<Int>("maxClients") ?: 3

                if (sUuid == null || rUuid == null || tUuid == null) {
                    result.error("INVALID_ARGS", "Thiếu UUID cấu hình BLE", null)
                    return
                }
                startGattServer(sUuid, rUuid, tUuid, roomName, result)
            }
            "notifyPeer" -> {
                val peerId = call.argument<String>("peerId")
                val data = call.argument<ByteArray>("data")
                if (peerId != null && data != null) {
                    notifyPeer(peerId, data)
                    result.success(true)
                } else {
                    result.error("INVALID_ARGS", "Thiếu peerId hoặc data", null)
                }
            }
            "stopServer" -> {
                stopGattServer()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startGattServer(
        sUuidStr: String,
        rxUuidStr: String,
        txUuidStr: String,
        roomName: String,
        result: MethodChannel.Result
    ) {
        stopGattServer()

        bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        val adapter = bluetoothManager?.adapter
        if (adapter == null || !adapter.isEnabled) {
            result.error("BT_OFF", "Bluetooth chưa bật trên thiết bị Host", null)
            return
        }

        serviceUuid = UUID.fromString(sUuidStr)
        rxUuid = UUID.fromString(rxUuidStr)
        txUuid = UUID.fromString(txUuidStr)

        gattServer = bluetoothManager?.openGattServer(context, gattCallback)
        if (gattServer == null) {
            result.error("GATT_INIT_FAILED", "Không khởi tạo được BluetoothGattServer", null)
            return
        }

        val service = BluetoothGattService(serviceUuid, BluetoothGattService.SERVICE_TYPE_PRIMARY)

        val rxChar = BluetoothGattCharacteristic(
            rxUuid,
            BluetoothGattCharacteristic.PROPERTY_WRITE or
                BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE,
            BluetoothGattCharacteristic.PERMISSION_WRITE
        )

        val txChar = BluetoothGattCharacteristic(
            txUuid,
            BluetoothGattCharacteristic.PROPERTY_NOTIFY or
                BluetoothGattCharacteristic.PROPERTY_READ,
            BluetoothGattCharacteristic.PERMISSION_READ
        )
        val cccd = BluetoothGattDescriptor(
            CCCD_UUID,
            BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
        )
        txChar.addDescriptor(cccd)
        txCharacteristic = txChar

        service.addCharacteristic(rxChar)
        service.addCharacteristic(txChar)
        gattServer?.addService(service)

        advertiser = adapter.bluetoothLeAdvertiser
        if (advertiser == null) {
            result.error("NO_ADVERTISER", "Thiết bị không hỗ trợ BLE Advertising (Peripheral)", null)
            return
        }

        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setConnectable(true)
            .setTimeout(0)
            .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
            .build()

        // advData: chỉ chứa Service UUID (21 bytes, luôn < 31 bytes)
        val advData = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addServiceUuid(ParcelUuid(serviceUuid))
            .build()

        // scanResponse: truyền tên phòng ngắn gọn qua ManufacturerData (<= 16 bytes, không dùng tên máy Samsung)
        val safeRoomBytes = roomName
            .replace(Regex("[^A-Za-z0-9\\-_]"), "")
            .take(12)
            .toByteArray(Charsets.UTF_8)
        val scanResponse = AdvertiseData.Builder()
            .setIncludeDeviceName(false)
            .setIncludeTxPowerLevel(false)
            .addManufacturerData(0x1305, safeRoomBytes)
            .build()

        advertiser?.startAdvertising(settings, advData, scanResponse, advertiseCallback)
        result.success(true)
    }

    @SuppressLint("MissingPermission")
    private fun notifyPeer(peerId: String, data: ByteArray) {
        val device = connectedPeers[peerId] ?: return
        val server = gattServer ?: return
        val txChar = txCharacteristic ?: return
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
            server.notifyCharacteristicChanged(device, txChar, false, data)
        } else {
            @Suppress("DEPRECATION")
            txChar.value = data
            @Suppress("DEPRECATION")
            server.notifyCharacteristicChanged(device, txChar, false)
        }
    }

    @SuppressLint("MissingPermission")
    fun stopGattServer() {
        try {
            advertiser?.stopAdvertising(advertiseCallback)
        } catch (_: Exception) {}
        try {
            gattServer?.close()
        } catch (_: Exception) {}
        connectedPeers.clear()
        gattServer = null
        advertiser = null
        txCharacteristic = null
    }

    private fun emitEvent(map: Map<String, Any>) {
        mainHandler.post { eventSink?.success(map) }
    }

    private val advertiseCallback = object : AdvertiseCallback() {
        override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
            emitEvent(mapOf("event" to "advertisingStarted"))
        }

        override fun onStartFailure(errorCode: Int) {
            emitEvent(mapOf("event" to "advertisingFailed", "code" to errorCode))
        }
    }

    private val gattCallback = object : BluetoothGattServerCallback() {
        @SuppressLint("MissingPermission")
        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) {
            val peerId = device.address
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                if (connectedPeers.size >= maxClients) {
                    gattServer?.cancelConnection(device)
                    return
                }
                connectedPeers[peerId] = device
                emitEvent(mapOf("event" to "peerConnected", "peerId" to peerId))
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                connectedPeers.remove(peerId)
                emitEvent(mapOf("event" to "peerDisconnected", "peerId" to peerId))
            }
        }

        @SuppressLint("MissingPermission")
        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            if (characteristic.uuid == rxUuid && value != null) {
                emitEvent(
                    mapOf(
                        "event" to "dataReceived",
                        "peerId" to device.address,
                        "data" to value
                    )
                )
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
        }

        @SuppressLint("MissingPermission")
        override fun onDescriptorWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
        }
    }
}
