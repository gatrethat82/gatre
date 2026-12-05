import 'dart:convert';

/// Định nghĩa các loại gói tin truyền qua Bluetooth (BLE GATT).
enum MessageType {
  joinRequest,
  joinAccept,
  roomUpdate,
  playerReady,
  gameStart,
  playCards,
  passTurn,
  gameStateSync,
  quickChat,
  gameOver,
  ping,
  pong,
}

class GameMessage {
  final MessageType type;
  final int seq;
  final String senderId;
  final Map<String, dynamic> payload;

  const GameMessage({
    required this.type,
    required this.seq,
    required this.senderId,
    required this.payload,
  });

  String encode() => jsonEncode({
        't': type.name,
        'q': seq,
        's': senderId,
        'p': payload,
      });

  factory GameMessage.decode(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return GameMessage(
      type: MessageType.values.byName(map['t'] as String),
      seq: map['q'] as int,
      senderId: map['s'] as String,
      payload: Map<String, dynamic>.from(map['p'] as Map),
    );
  }
}

/// Bộ phân mảnh gói tin cho giới hạn MTU của Bluetooth Low Energy.
/// Header 3 byte: [msgId (0..255), chunkIndex, totalChunks]
class BlePacketFramer {
  static const int defaultChunkSize = 175;
  static int _msgCounter = 0;

  static List<List<int>> split(
    String jsonPayload, {
    int chunkSize = defaultChunkSize,
  }) {
    final bytes = utf8.encode(jsonPayload);
    final total = (bytes.length / chunkSize).ceil().clamp(1, 255);
    final msgId = (_msgCounter++) & 0xFF;
    final frames = <List<int>>[];

    for (var i = 0; i < total; i++) {
      final start = i * chunkSize;
      final end =
          (start + chunkSize > bytes.length) ? bytes.length : start + chunkSize;
      frames.add([msgId, i, total, ...bytes.sublist(start, end)]);
    }
    return frames;
  }
}

/// Bộ ghép các frame BLE nhận được từ từng thiết bị (peerId) thành GameMessage hoàn chỉnh.
class BlePacketAssembler {
  // key: "$peerId:$msgId" -> Map<chunkIndex, bytes>
  final Map<String, _PendingPacket> _buffers = {};

  GameMessage? addFrame(String peerId, List<int> frame) {
    if (frame.length < 3) return null;
    final msgId = frame[0];
    final index = frame[1];
    final total = frame[2];
    if (total <= 0 || index >= total) return null;

    final key = '$peerId:$msgId';
    final pending = _buffers.putIfAbsent(
      key,
      () => _PendingPacket(total: total, createdAt: DateTime.now()),
    );
    pending.chunks[index] = frame.sublist(3);

    _evictStale();

    if (pending.chunks.length == pending.total) {
      _buffers.remove(key);
      final combined = <int>[];
      for (var i = 0; i < pending.total; i++) {
        final part = pending.chunks[i];
        if (part == null) return null;
        combined.addAll(part);
      }
      try {
        final rawJson = utf8.decode(combined);
        return GameMessage.decode(rawJson);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  void clearPeer(String peerId) {
    _buffers.removeWhere((k, _) => k.startsWith('$peerId:'));
  }

  void _evictStale() {
    final now = DateTime.now();
    _buffers.removeWhere(
      (_, p) => now.difference(p.createdAt).inSeconds > 10,
    );
  }
}

class _PendingPacket {
  final int total;
  final DateTime createdAt;
  final Map<int, List<int>> chunks = {};

  _PendingPacket({required this.total, required this.createdAt});
}
