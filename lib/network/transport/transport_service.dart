import 'dart:async';
import '../protocol/message.dart';

class DiscoveredRoom {
  final String deviceId;
  final String roomName;
  final int playerCount;
  final int rssi;

  const DiscoveredRoom({
    required this.deviceId,
    required this.roomName,
    required this.playerCount,
    required this.rssi,
  });
}

/// Interface trừu tượng cho lớp truyền tin Bluetooth (BLE hoặc Mock).
abstract class BluetoothTransportService {
  static const String gameServiceUuid = '7a8f2c10-5b4d-4f19-9a11-000000001305';
  static const String rxCharUuid = '7a8f2c11-5b4d-4f19-9a11-000000001305';
  static const String txCharUuid = '7a8f2c12-5b4d-4f19-9a11-000000001305';

  Stream<List<DiscoveredRoom>> get discoveredRooms;
  Stream<GameMessage> get incomingMessages;
  Stream<String> get connectionEvents;

  /// Host: mở phòng và phát tín hiệu BLE Advertising.
  Future<void> startHosting({required String roomCode, required String hostName});

  /// Client: quét các phòng Tiến Lên xung quanh qua Bluetooth.
  Future<void> startScanning();

  /// Client: kết nối tới máy Host theo deviceId.
  Future<void> connectToHost(String deviceId);

  /// Gửi gói tin tới 1 peer cụ thể (Host -> 1 Client để chia bài kín, không lộ bài).
  Future<void> sendToPeer(String peerId, GameMessage message);

  /// Broadcast tới tất cả peer đang kết nối (Host -> All Clients).
  Future<void> broadcast(GameMessage message);

  Future<void> disconnectAll();
}
