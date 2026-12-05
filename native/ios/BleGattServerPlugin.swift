import Foundation
import CoreBluetooth
import Flutter

/// Native iOS BLE GATT Server (CoreBluetooth CBPeripheralManager) hỗ trợ tối đa 3 Client.
class BleGattServerPlugin: NSObject, FlutterStreamHandler, CBPeripheralManagerDelegate {
    private var methodChannel: FlutterMethodChannel?
    private var eventChannel: FlutterEventChannel?
    private var eventSink: FlutterEventSink?

    private var peripheralManager: CBPeripheralManager?
    private var txCharacteristic: CBMutableCharacteristic?
    private var serviceUuid: CBUUID?
    private var rxUuid: CBUUID?
    private var txUuid: CBUUID?
    private var roomName: String = "TLMN-Room"
    private var maxClients: Int = 3

    private var subscribedCentrals: [String: CBCentral] = [:]

    func register(with messenger: FlutterBinaryMessenger) {
        methodChannel = FlutterMethodChannel(name: "tien_len_bluetooth/gatt_server", binaryMessenger: messenger)
        eventChannel = FlutterEventChannel(name: "tien_len_bluetooth/gatt_events", binaryMessenger: messenger)

        eventChannel?.setStreamHandler(self)
        methodChannel?.setMethodCallHandler { [weak self] call, result in
            self?.handle(call: call, result: result)
        }
    }

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        return nil
    }

    private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "startServer":
            guard let args = call.arguments as? [String: Any],
                  let sUuid = args["serviceUuid"] as? String,
                  let rUuid = args["rxCharUuid"] as? String,
                  let tUuid = args["txCharUuid"] as? String else {
                result(FlutterError(code: "INVALID_ARGS", message: "Thiếu UUID BLE", details: nil))
                return
            }
            self.serviceUuid = CBUUID(string: sUuid)
            self.rxUuid = CBUUID(string: rUuid)
            self.txUuid = CBUUID(string: tUuid)
            self.roomName = (args["roomName"] as? String) ?? "TLMN-Room"
            self.maxClients = (args["maxClients"] as? Int) ?? 3
            self.subscribedCentrals.removeAll()
            self.peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
            result(true)

        case "notifyPeer":
            guard let args = call.arguments as? [String: Any],
                  let peerId = args["peerId"] as? String,
                  let typedData = args["data"] as? FlutterStandardTypedData,
                  let central = subscribedCentrals[peerId],
                  let txChar = txCharacteristic else {
                result(false)
                return
            }
            let sent = peripheralManager?.updateValue(typedData.data, for: txChar, onSubscribedCentrals: [central]) ?? false
            result(sent)

        case "stopServer":
            peripheralManager?.stopAdvertising()
            peripheralManager?.removeAllServices()
            subscribedCentrals.removeAll()
            peripheralManager = nil
            result(true)

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn,
              let sUuid = serviceUuid,
              let rUuid = rxUuid,
              let tUuid = txUuid else { return }

        let rxChar = CBMutableCharacteristic(
            type: rUuid,
            properties: [.write, .writeWithoutResponse],
            value: nil,
            permissions: [.writeable]
        )
        let txChar = CBMutableCharacteristic(
            type: tUuid,
            properties: [.notify, .read],
            value: nil,
            permissions: [.readable]
        )
        self.txCharacteristic = txChar

        let service = CBMutableService(type: sUuid, primary: true)
        service.characteristics = [rxChar, txChar]
        peripheral.add(service)
        peripheral.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [sUuid],
            CBAdvertisementDataLocalNameKey: roomName
        ])
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        let peerId = central.identifier.uuidString
        guard subscribedCentrals.count < maxClients else { return }
        subscribedCentrals[peerId] = central
        eventSink?(["event": "peerConnected", "peerId": peerId])
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        let peerId = central.identifier.uuidString
        subscribedCentrals.removeValue(forKey: peerId)
        eventSink?(["event": "peerDisconnected", "peerId": peerId])
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for req in requests {
            if req.characteristic.uuid == rxUuid, let data = req.value {
                let peerId = req.central.identifier.uuidString
                eventSink?([
                    "event": "dataReceived",
                    "peerId": peerId,
                    "data": FlutterStandardTypedData(bytes: data)
                ])
            }
            peripheral.respond(to: req, withResult: .success)
        }
    }
}
