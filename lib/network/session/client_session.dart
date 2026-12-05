import 'dart:async';
import '../../domain/models/card.dart';
import '../protocol/message.dart';
import '../transport/transport_service.dart';

/// Phía Client kết nối tới máy Host qua Bluetooth BLE.
class ClientSession {
  final BluetoothTransportService transport;
  final String playerId;
  final String playerName;

  List<PlayingCard> myHand = [];
  List<Map<String, dynamic>> playersSummary = [];
  String? currentTurnPlayerId;
  List<PlayingCard> tableCards = [];
  bool isPlaying = false;

  final _stateController = StreamController<void>.broadcast();
  int _seq = 0;
  StreamSubscription<GameMessage>? _msgSub;

  ClientSession({
    required this.transport,
    required this.playerId,
    required this.playerName,
  });

  Stream<void> get onStateChanged => _stateController.stream;

  Future<void> joinHost(String hostDeviceId) async {
    await transport.connectToHost(hostDeviceId);
    _msgSub = transport.incomingMessages.listen(_handleHostMessage);

    await transport.sendToPeer(
      'host',
      GameMessage(
        type: MessageType.joinRequest,
        seq: _seq++,
        senderId: playerId,
        payload: {
          'peerId': playerId,
          'name': playerName,
        },
      ),
    );
  }

  Future<void> sendPlayCards(List<PlayingCard> cards) async {
    await transport.sendToPeer(
      'host',
      GameMessage(
        type: MessageType.playCards,
        seq: _seq++,
        senderId: playerId,
        payload: {'cards': cards.map((c) => c.toJson()).toList()},
      ),
    );
  }

  Future<void> sendPassTurn() async {
    await transport.sendToPeer(
      'host',
      GameMessage(
        type: MessageType.passTurn,
        seq: _seq++,
        senderId: playerId,
        payload: const {},
      ),
    );
  }

  void _handleHostMessage(GameMessage msg) {
    switch (msg.type) {
      case MessageType.joinAccept:
      case MessageType.roomUpdate:
        playersSummary = (msg.payload['players'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _stateController.add(null);
        break;

      case MessageType.gameStart:
        myHand = (msg.payload['myHand'] as List<dynamic>? ?? [])
            .map((e) => PlayingCard.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
          ..sort();
        currentTurnPlayerId = msg.payload['turnPlayerId'] as String?;
        playersSummary = (msg.payload['players'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        tableCards = [];
        isPlaying = true;
        _stateController.add(null);
        break;

      case MessageType.gameStateSync:
        currentTurnPlayerId = msg.payload['turnPlayerId'] as String?;
        isPlaying = msg.payload['isPlaying'] as bool? ?? true;
        playersSummary = (msg.payload['players'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final comboMap = msg.payload['tableCombo'] as Map?;
        if (comboMap != null && comboMap['cards'] is List) {
          tableCards = (comboMap['cards'] as List)
              .map((e) => PlayingCard.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        } else {
          tableCards = [];
        }
        _stateController.add(null);
        break;

      default:
        break;
    }
  }

  Future<void> dispose() async {
    await _msgSub?.cancel();
    await transport.disconnectAll();
    await _stateController.close();
  }
}
