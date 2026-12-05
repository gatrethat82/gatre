import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../network/session/client_session.dart';
import '../../network/session/host_session.dart';
import '../../network/transport/ble_transport.dart';
import '../../network/transport/transport_service.dart';

class BluetoothLobbyScreen extends StatefulWidget {
  final VoidCallback onOpenDemoTable;

  const BluetoothLobbyScreen({
    super.key,
    required this.onOpenDemoTable,
  });

  @override
  State<BluetoothLobbyScreen> createState() => _BluetoothLobbyScreenState();
}

class _BluetoothLobbyScreenState extends State<BluetoothLobbyScreen> {
  final _nameController = TextEditingController(text: 'Player');
  final _transport = BleTransport();

  HostSession? _hostSession;
  ClientSession? _clientSession;
  List<DiscoveredRoom> _rooms = [];
  String _status = 'Chọn Tạo phòng (Host) hoặc Quét tìm phòng qua Bluetooth';
  bool _isScanning = false;

  StreamSubscription<List<DiscoveredRoom>>? _roomsSub;
  StreamSubscription<void>? _sessionSub;
  StreamSubscription<String>? _connEvtSub;

  @override
  void initState() {
    super.initState();
    _roomsSub = _transport.discoveredRooms.listen((list) {
      if (mounted) setState(() => _rooms = list);
    });
    _connEvtSub = _transport.connectionEvents.listen((evt) {
      if (!mounted) return;
      setState(() {
        if (evt == 'ADV_OK') {
          _status = '🔵 Đang phát sóng Bluetooth BLE thành công! Chờ máy khác tìm phòng...';
        } else if (evt.startsWith('ADV_FAILED:')) {
          _status = '❌ Lỗi phát sóng BLE ($evt). Hãy kiểm tra Bluetooth đã bật chưa.';
        } else if (evt.startsWith('PEER_CONNECTED:')) {
          _status = '✅ Có thiết bị vừa kết nối BLE! Đang chờ gói xin vào phòng...';
        } else if (evt.startsWith('CONNECTED_TO_HOST:')) {
          _status = '✅ Đã kết nối máy Host! Đang xin vào phòng...';
        }
      });
    });
  }

  @override
  void dispose() {
    _roomsSub?.cancel();
    _sessionSub?.cancel();
    _connEvtSub?.cancel();
    _hostSession?.dispose();
    _clientSession?.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _createHostRoom() async {
    final code = (100000 + Random().nextInt(899999)).toString();
    final name = _nameController.text.trim().isEmpty
        ? 'Host'
        : _nameController.text.trim();
    setState(() => _status = 'Đang mở phòng BLE $code...');
    try {
      final host = HostSession(
        transport: _transport,
        roomCode: code,
        hostId: 'host_$code',
        hostName: name,
      );
      await host.startRoom();
      _sessionSub?.cancel();
      _sessionSub = host.onStateChanged.listen((_) {
        if (mounted) setState(() {});
      });
      setState(() {
        _hostSession = host;
        _status = 'Đã mở phòng Bluetooth: TLMN-$code ($name) — Đang chờ 2–4 người...';
      });
    } catch (e) {
      setState(() => _status = 'Lỗi mở phòng BLE: $e');
    }
  }

  Future<void> _scanRooms() async {
    setState(() {
      _isScanning = true;
      _status = 'Đang quét phòng Tiến Lên xung quanh qua Bluetooth...';
    });
    try {
      await _transport.startScanning();
    } catch (e) {
      setState(() => _status = 'Lỗi quét BLE: $e');
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _joinRoom(DiscoveredRoom room) async {
    final name = _nameController.text.trim().isEmpty
        ? 'Client'
        : _nameController.text.trim();
    setState(() => _status = 'Đang kết nối tới ${room.roomName}...');
    try {
      final client = ClientSession(
        transport: _transport,
        playerId: 'p_${DateTime.now().millisecondsSinceEpoch}',
        playerName: name,
      );
      await client.joinHost(room.deviceId);
      _sessionSub?.cancel();
      _sessionSub = client.onStateChanged.listen((_) {
        if (mounted) setState(() {});
      });
      setState(() {
        _clientSession = client;
        _status = 'Đã kết nối phòng ${room.roomName}! Chờ Host bắt đầu...';
      });
    } catch (e) {
      setState(() => _status = 'Không kết nối được: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hostPlayers = _hostSession?.engine.players ?? [];

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.0,
            colors: [Color(0xFF1F6E43), Color(0xFF0A381F), Color(0xFF041C0F)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Cột trái: Thông tin & Nút chính
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TIẾN LÊN MIỀN NAM BLUETOOTH',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFE082),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Tên hiển thị của bạn',
                          filled: true,
                          fillColor: Colors.black26,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _createHostRoom,
                            icon: const Icon(Icons.bluetooth_audio),
                            label: const Text('Tạo phòng (Host)'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: _isScanning ? null : _scanRooms,
                            icon: const Icon(Icons.bluetooth_searching),
                            label: Text(_isScanning ? 'Đang quét...' : 'Tìm phòng (Join)'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1565C0),
                              foregroundColor: Colors.white,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: widget.onOpenDemoTable,
                            icon: const Icon(Icons.play_arrow, color: Color(0xFFFFE082)),
                            label: const Text(
                              'Mở bàn chơi thử',
                              style: TextStyle(color: Color(0xFFFFE082)),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          _status,
                          style: const TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                // Cột phải: Danh sách phòng BLE hoặc người trong phòng Host
                Expanded(
                  flex: 5,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFD4AF37)),
                    ),
                    child: _hostSession != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Phòng Host (${hostPlayers.length}/4 người)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFE082),
                                ),
                              ),
                              const Divider(color: Colors.white24),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: hostPlayers.length,
                                  itemBuilder: (_, i) => ListTile(
                                    dense: true,
                                    leading: const Icon(Icons.person, color: Colors.lightGreenAccent),
                                    title: Text(hostPlayers[i].name),
                                    trailing: Text(i == 0 ? 'HOST' : 'BLE'),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: hostPlayers.length >= 2
                                      ? () async {
                                          await _hostSession!.startGame();
                                          widget.onOpenDemoTable();
                                        }
                                      : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFE65100),
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('BẮT ĐẦU VÁN (2–4 NGƯỜI)'),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Phòng Bluetooth xung quanh',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFE082),
                                ),
                              ),
                              const Divider(color: Colors.white24),
                              Expanded(
                                child: _rooms.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'Bấm "Tìm phòng" để quét thiết bị Host gần bạn',
                                          style: TextStyle(color: Colors.white54, fontSize: 12),
                                          textAlign: TextAlign.center,
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: _rooms.length,
                                        itemBuilder: (_, i) {
                                          final r = _rooms[i];
                                          return ListTile(
                                            dense: true,
                                            leading: const Icon(Icons.bluetooth, color: Colors.lightBlueAccent),
                                            title: Text(r.roomName),
                                            subtitle: Text('Tín hiệu: ${r.rssi} dBm'),
                                            trailing: ElevatedButton(
                                              onPressed: () => _joinRoom(r),
                                              child: const Text('Vào'),
                                            ),
                                          );
                                        },
                                      ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
