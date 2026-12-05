import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../../core/utils/bluetooth_permission_helper.dart';
import '../protocol/message.dart';
import 'transport_service.dart';

/// Triển khai BLE thực tế cho Android & iOS:
/// - Client (Central): dùng flutter_blue_plus quét, kết nối, nâng MTU, Write RX_CHAR, Notify TX_CHAR.
/// - Host (Peripheral / GATT Server): dùng MethodChannel + EventChannel gọi Native Android/iOS GATT Server.
class BleTransport implements BluetoothTransportService {
  static const MethodChannel _gattMethod =
      MethodChannel('tien_len_bluetooth/gatt_server');
  static const EventChannel _gattEvents =
      EventChannel('tien_len_bluetooth/gatt_events');

  final _roomsController = StreamController<List<DiscoveredRoom>>.broadcast();
  final _messageController = StreamController<GameMessage>.broadcast();
  final _eventController = StreamController<String>.broadcast();
  final _assembler = BlePacketAssembler();

  final Map<String, DiscoveredRoom> _foundRooms = {};
  final Set<String> _connectedClientPeerIds = {};

  bool _isHost = false;
  int _negotiatedChunkSize = BlePacketFramer.defaultChunkSize;

  // Client-side BLE handles
  BluetoothDevice? _connectedHostDevice;
  BluetoothCharacteristic? _rxChar;
  BluetoothCharacteristic? _txChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _txNotifySub;
  StreamSubscription<BluetoothConnectionState>? _hostConnSub;
  StreamSubscription<dynamic>? _gattEventSub;

  @override
  Stream<List<DiscoveredRoom>> get discoveredRooms => _roomsController.stream;

  @override
  Stream<GameMessage> get incomingMessages => _messageController.stream;

  @override
  Stream<String> get connectionEvents => _eventController.stream;

  Set<String> get connectedPeerIds => Set.unmodifiable(_connectedClientPeerIds);

  /// Host: mở phòng BLE GATT Server và phát tín hiệu Advertising.
  @override
  Future<void> startHosting({
    required String roomCode,
    required String hostName,
  }) async {
    final granted = await BluetoothPermissionHelper.requestAll();
    if (!granted) {
      throw StateError('Chưa được cấp quyền Bluetooth để mở phòng.');
    }

    await disconnectAll();
    _isHost = true;

    _gattEventSub = _gattEvents.receiveBroadcastStream().listen(
      _onNativeGattEvent,
      onError: (err) => _eventController.add('GATT_ERROR:$err'),
    );

    await _gattMethod.invokeMethod('startServer', {
      'serviceUuid': BluetoothTransportService.gameServiceUuid,
      'rxCharUuid': BluetoothTransportService.rxCharUuid,
      'txCharUuid': BluetoothTransportService.txCharUuid,
      'roomName': 'TLMN-${roomCode.substring(0, roomCode.length > 4 ? 4 : roomCode.length)}',
      'maxClients': 3, // Host + 3 Clients = tối đa 4 người chơi
    });

    _eventController.add('HOST_STARTED:$roomCode');
  }

  /// Client: quét các phòng Tiến Lên Miền Nam xung quanh qua BLE.
  @override
  Future<void> startScanning() async {
    final granted = await BluetoothPermissionHelper.requestAll();
    if (!granted) {
      throw StateError('Chưa được cấp quyền Bluetooth để quét phòng.');
    }

    _foundRooms.clear();
    _roomsController.add([]);

    await FlutterBluePlus.stopScan();
    await _scanSub?.cancel();

    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        String name = r.advertisementData.advName;
        final mData = r.advertisementData.manufacturerData[0x1305];
        if (mData != null && mData.isNotEmpty) {
          try {
            name = String.fromCharCodes(mData);
          } catch (_) {}
        }
        if (name.isEmpty) name = r.device.platformName;

        final hasGameUuid = r.advertisementData.serviceUuids.any(
          (u) =>
              u.toString().toLowerCase() ==
              BluetoothTransportService.gameServiceUuid,
        );
        if (hasGameUuid || name.startsWith('TLMN-') || mData != null) {
          _foundRooms[r.device.remoteId.str] = DiscoveredRoom(
            deviceId: r.device.remoteId.str,
            roomName: name.isNotEmpty ? name : 'Phòng Tiến Lên',
            playerCount: 1,
            rssi: r.rssi,
          );
        }
      }
      _roomsController.add(_foundRooms.values.toList());
    });

    await FlutterBluePlus.startScan(
      withServices: [Guid(BluetoothTransportService.gameServiceUuid)],
      timeout: const Duration(seconds: 15),
    );
  }

  /// Client: kết nối tới máy Host theo deviceId.
  @override
  Future<void> connectToHost(String deviceId) async {
    await FlutterBluePlus.stopScan();
    _isHost = false;

    final device = BluetoothDevice.fromId(deviceId);
    _connectedHostDevice = device;

    await device.connect(
      timeout: const Duration(seconds: 12),
      autoConnect: false,
    );

    _hostConnSub = device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _eventController.add('HOST_DISCONNECTED');
      }
    });

    // Yêu cầu nâng MTU để truyền gói JSON bài nhanh hơn (Android)
    try {
      final mtu = await device.requestMtu(247);
      _negotiatedChunkSize = (mtu - 10).clamp(20, 230);
    } catch (_) {
      _negotiatedChunkSize = 175;
    }

    final services = await device.discoverServices();
    final gameService = services.firstWhere(
      (s) =>
          s.uuid.toString().toLowerCase() ==
          BluetoothTransportService.gameServiceUuid,
      orElse: () => throw StateError('Không tìm thấy BLE Service của game.'),
    );

    for (final c in gameService.characteristics) {
      final uuid = c.uuid.toString().toLowerCase();
      if (uuid == BluetoothTransportService.rxCharUuid) _rxChar = c;
      if (uuid == BluetoothTransportService.txCharUuid) _txChar = c;
    }

    if (_rxChar == null || _txChar == null) {
      throw StateError('Thiếu RX/TX Characteristic trên máy Host.');
    }

    await _txChar!.setNotifyValue(true);
    _txNotifySub = _txChar!.onValueReceived.listen((bytes) {
      final msg = _assembler.addFrame('host', bytes);
      if (msg != null) _messageController.add(msg);
    });

    _eventController.add('CONNECTED_TO_HOST:$deviceId');
  }

  /// Gửi gói tin tới 1 peer cụ thể (Host -> 1 Client để chia bài kín).
  @override
  Future<void> sendToPeer(String peerId, GameMessage message) async {
    final frames = BlePacketFramer.split(
      message.encode(),
      chunkSize: _negotiatedChunkSize,
    );

    if (_isHost) {
      for (final frame in frames) {
        await _gattMethod.invokeMethod('notifyPeer', {
          'peerId': peerId,
          'data': Uint8List.fromList(frame),
        });
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
    } else {
      // Client gửi lên Host qua RX_CHAR (dùng Write With Response để không mất gói)
      final rx = _rxChar;
      if (rx == null) return;
      for (final frame in frames) {
        await rx.write(frame, withoutResponse: false);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }
  }

  /// Broadcast tới toàn bộ Client đang kết nối (Host -> All Clients).
  @override
  Future<void> broadcast(GameMessage message) async {
    if (!_isHost) {
      await sendToPeer('host', message);
      return;
    }
    for (final peerId in _connectedClientPeerIds.toList()) {
      await sendToPeer(peerId, message);
    }
  }

  void _onNativeGattEvent(dynamic rawEvent) {
    if (rawEvent is! Map) return;
    final eventType = rawEvent['event'] as String?;
    final peerId = rawEvent['peerId'] as String? ?? 'unknown';

    switch (eventType) {
      case 'advertisingStarted':
        _eventController.add('ADV_OK');
        break;
      case 'advertisingFailed':
        _eventController.add('ADV_FAILED:${rawEvent['code']}');
        break;
      case 'peerConnected':
        _connectedClientPeerIds.add(peerId);
        _eventController.add('PEER_CONNECTED:$peerId');
        break;
      case 'peerDisconnected':
        _connectedClientPeerIds.remove(peerId);
        _assembler.clearPeer(peerId);
        _eventController.add('PEER_DISCONNECTED:$peerId');
        break;
      case 'dataReceived':
        final bytes = (rawEvent['data'] as Uint8List?)?.toList();
        if (bytes != null) {
          final msg = _assembler.addFrame(peerId, bytes);
          if (msg != null) {
            // Đính kèm peerId (MAC address BLE thật) để HostSession trả lời đúng thiết bị
            final enriched = GameMessage(
              type: msg.type,
              seq: msg.seq,
              senderId: msg.senderId,
              payload: {
                ...msg.payload,
                '_transportPeerId': peerId,
              },
            );
            _messageController.add(enriched);
          }
        }
        break;
    }
  }

  @override
  Future<void> disconnectAll() async {
    await _scanSub?.cancel();
    await _txNotifySub?.cancel();
    await _hostConnSub?.cancel();
    await _gattEventSub?.cancel();

    if (_isHost) {
      try {
        await _gattMethod.invokeMethod('stopServer');
      } catch (_) {}
    } else {
      try {
        await _connectedHostDevice?.disconnect();
      } catch (_) {}
    }

    _connectedHostDevice = null;
    _rxChar = null;
    _txChar = null;
    _connectedClientPeerIds.clear();
    _isHost = false;
  }

  void dispose() {
    disconnectAll();
    _roomsController.close();
    _messageController.close();
    _eventController.close();
  }
}
