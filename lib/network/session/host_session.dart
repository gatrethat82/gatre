import 'dart:async';
import '../../domain/engine/game_engine.dart';
import '../../domain/models/card.dart';
import '../protocol/message.dart';
import '../transport/transport_service.dart';

/// Quản lý phòng và trọng tài (Authoritative Host) cho 2-4 người chơi qua Bluetooth.
class HostSession {
  final BluetoothTransportService transport;
  final String roomCode;
  final String hostId;
  final String hostName;

  late final TienLenGameEngine engine;
  final Map<String, String> _playerToPeerId = {};
  final _stateController = StreamController<void>.broadcast();

  int _seq = 0;
  StreamSubscription<GameMessage>? _msgSub;
  StreamSubscription<String>? _evtSub;

  HostSession({
    required this.transport,
    required this.roomCode,
    required this.hostId,
    required this.hostName,
  }) {
    engine = TienLenGameEngine(
      players: [
        PlayerSeat(id: hostId, name: hostName, score: 0, isReady: true),
      ],
    );
  }

  Stream<void> get onStateChanged => _stateController.stream;

  Future<void> startRoom() async {
    await transport.startHosting(roomCode: roomCode, hostName: hostName);
    _msgSub = transport.incomingMessages.listen(_handleClientMessage);
    _evtSub = transport.connectionEvents.listen((evt) {
      if (evt.startsWith('PEER_DISCONNECTED:')) {
        final peerId = evt.substring('PEER_DISCONNECTED:'.length);
        _handlePeerDisconnected(peerId);
      }
      _stateController.add(null);
    });
    _stateController.add(null);
  }

  Future<void> startGame() async {
    if (engine.players.length < 2) {
      throw StateError('Cần ít nhất 2 người chơi để bắt đầu ván.');
    }
    engine.startNewGame();

    // Chia bài kín: mỗi Client CHỈ nhận đúng 13 lá của riêng mình qua sendToPeer
    for (final p in engine.players) {
      if (p.id == hostId) continue;
      final peerId = _playerToPeerId[p.id];
      if (peerId == null) continue;
      await transport.sendToPeer(
        peerId,
        GameMessage(
          type: MessageType.gameStart,
          seq: _seq++,
          senderId: hostId,
          payload: {
            'myHand': p.hand.map((c) => c.toJson()).toList(),
            'turnPlayerId': engine.currentPlayer.id,
            'players': _publicPlayersSummary(),
          },
        ),
      );
    }
    _stateController.add(null);
  }

  Future<String?> hostPlayCards(List<PlayingCard> cards) async {
    final err = engine.playCards(hostId, cards);
    if (err == null) await _broadcastSync();
    _stateController.add(null);
    return err;
  }

  Future<String?> hostPassTurn() async {
    final err = engine.passTurn(hostId);
    if (err == null) await _broadcastSync();
    _stateController.add(null);
    return err;
  }

  Future<void> _handleClientMessage(GameMessage msg) async {
    switch (msg.type) {
      case MessageType.joinRequest:
        if (engine.players.length >= 4 || engine.isPlaying) return;
        final peerId = msg.payload['_transportPeerId'] as String? ??
            msg.payload['peerId'] as String? ??
            msg.senderId;
        final name = msg.payload['name'] as String? ?? 'Khách';
        final exists = engine.players.any((p) => p.id == msg.senderId);
        if (!exists) {
          engine.players.add(
            PlayerSeat(id: msg.senderId, name: name, score: 0, isReady: true),
          );
          _playerToPeerId[msg.senderId] = peerId;
        }
        await transport.sendToPeer(
          peerId,
          GameMessage(
            type: MessageType.joinAccept,
            seq: _seq++,
            senderId: hostId,
            payload: {
              'roomCode': roomCode,
              'players': _publicPlayersSummary(),
            },
          ),
        );
        await _broadcastRoomUpdate();
        _stateController.add(null);
        break;

      case MessageType.playCards:
        final rawCards = (msg.payload['cards'] as List<dynamic>? ?? [])
            .map((e) => PlayingCard.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        final err = engine.playCards(msg.senderId, rawCards);
        if (err == null) {
          await _broadcastSync();
          _stateController.add(null);
        }
        break;

      case MessageType.passTurn:
        final err = engine.passTurn(msg.senderId);
        if (err == null) {
          await _broadcastSync();
          _stateController.add(null);
        }
        break;

      case MessageType.quickChat:
        await transport.broadcast(msg);
        break;

      default:
        break;
    }
  }

  void _handlePeerDisconnected(String peerId) {
    String? disconnectedPlayerId;
    _playerToPeerId.forEach((pid, prId) {
      if (prId == peerId) disconnectedPlayerId = pid;
    });
    if (disconnectedPlayerId != null && !engine.isPlaying) {
      engine.players.removeWhere((p) => p.id == disconnectedPlayerId);
      _playerToPeerId.remove(disconnectedPlayerId);
      _broadcastRoomUpdate();
    }
  }

  Future<void> _broadcastRoomUpdate() async {
    await transport.broadcast(
      GameMessage(
        type: MessageType.roomUpdate,
        seq: _seq++,
        senderId: hostId,
        payload: {'players': _publicPlayersSummary()},
      ),
    );
  }

  Future<void> _broadcastSync() async {
    await transport.broadcast(
      GameMessage(
        type: MessageType.gameStateSync,
        seq: _seq++,
        senderId: hostId,
        payload: {
          'turnPlayerId': engine.currentPlayer.id,
          'lastPlayedPlayerId': engine.lastPlayedPlayerId,
          'tableCombo': engine.currentTableCombo?.toJson(),
          'specialEffect': engine.lastSpecialEffect,
          'isPlaying': engine.isPlaying,
          'rankings': engine.rankings,
          'players': _publicPlayersSummary(),
        },
      ),
    );
  }

  List<Map<String, dynamic>> _publicPlayersSummary() {
    return engine.players
        .map((p) => {
              'id': p.id,
              'name': p.name,
              'score': p.score,
              'cardCount': p.hand.length,
              'hasPassed': p.hasPassed,
              'isFinished': p.isFinished,
            })
        .toList();
  }

  Future<void> dispose() async {
    await _msgSub?.cancel();
    await _evtSub?.cancel();
    await transport.disconnectAll();
    await _stateController.close();
  }
}
