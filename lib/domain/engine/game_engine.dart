import '../models/card.dart';
import '../models/combo.dart';
import 'deck.dart';
import 'move_validator.dart';

class PlayerSeat {
  final String id;
  final String name;
  final int avatarIndex;
  int score;
  List<PlayingCard> hand;
  bool hasPassed;
  bool isFinished;
  bool isReady;

  PlayerSeat({
    required this.id,
    required this.name,
    this.avatarIndex = 0,
    this.score = 50000,
    List<PlayingCard>? hand,
    this.hasPassed = false,
    this.isFinished = false,
    this.isReady = false,
  }) : hand = hand ?? [];
}

class TablePlay {
  final String playerId;
  final CardCombo combo;

  const TablePlay({required this.playerId, required this.combo});
}

/// Core Game Engine Tiến Lên Miền Nam (chạy tại máy Host / Authoritative).
class TienLenGameEngine {
  final List<PlayerSeat> players;
  final int betAmount;

  int currentTurnIndex = 0;
  String? lastPlayedPlayerId;
  CardCombo? currentTableCombo;
  final List<TablePlay> roundHistory = [];
  final List<String> rankings = [];
  bool isFirstGame = true;
  bool isPlaying = false;
  String? lastSpecialEffect;
  String? lastWinnerId;

  TienLenGameEngine({
    required this.players,
    this.betAmount = 2000,
  });

  PlayerSeat get currentPlayer => players[currentTurnIndex];

  void startNewGame({String? previousWinnerId}) {
    if (players.length < 2 || players.length > 4) {
      throw StateError('Số người chơi phải từ 2 đến 4.');
    }
    final hands = Deck.deal(playerCount: players.length);
    for (var i = 0; i < players.length; i++) {
      players[i]
        ..hand = hands[i]
        ..hasPassed = false
        ..isFinished = false;
    }
    rankings.clear();
    roundHistory.clear();
    currentTableCombo = null;
    lastPlayedPlayerId = null;
    lastSpecialEffect = null;
    isPlaying = true;

    final effectiveWinnerId = previousWinnerId ?? lastWinnerId;
    if (isFirstGame || effectiveWinnerId == null) {
      // Ván đầu tiên: người có lá nhỏ nhất (ưu tiên 3♠) đánh trước
      var minIdx = 0;
      var minPower = 999;
      for (var i = 0; i < players.length; i++) {
        if (players[i].hand.first.power < minPower) {
          minPower = players[i].hand.first.power;
          minIdx = i;
        }
      }
      currentTurnIndex = minIdx;
    } else {
      final idx = players.indexWhere((p) => p.id == effectiveWinnerId);
      currentTurnIndex = idx >= 0 ? idx : 0;
    }
  }

  /// Xử lý hành động đánh bài. Trả về null nếu hợp lệ, hoặc chuỗi lỗi nếu sai luật.
  String? playCards(String playerId, List<PlayingCard> selected) {
    if (!isPlaying) return 'Ván đấu chưa bắt đầu.';
    if (currentPlayer.id != playerId) return 'Chưa tới lượt của bạn.';

    // Kiểm tra người chơi thực sự sở hữu các lá bài này
    for (final c in selected) {
      if (!currentPlayer.hand.contains(c)) {
        return 'Bài không hợp lệ.';
      }
    }

    final combo = ComboDetector.detect(selected);
    if (combo == null) return 'Tổ hợp bài không hợp lệ.';

    if (!MoveValidator.canBeat(
      candidate: combo,
      currentTableCombo: currentTableCombo,
    )) {
      return 'Bài không chặt được bộ hiện tại trên bàn.';
    }

    lastSpecialEffect = MoveValidator.specialEffectLabel(
      candidate: combo,
      currentTableCombo: currentTableCombo,
    );

    // Xóa lá bài khỏi tay người chơi
    for (final c in combo.cards) {
      currentPlayer.hand.remove(c);
    }

    currentTableCombo = combo;
    lastPlayedPlayerId = playerId;
    roundHistory.add(TablePlay(playerId: playerId, combo: combo));

    if (currentPlayer.hand.isEmpty) {
      currentPlayer.isFinished = true;
      rankings.add(playerId);
      _checkGameOver();
    }

    if (isPlaying) {
      _advanceTurn();
    }
    return null;
  }

  /// Xử lý hành động bỏ lượt.
  String? passTurn(String playerId) {
    if (!isPlaying) return 'Ván đấu chưa bắt đầu.';
    if (currentPlayer.id != playerId) return 'Chưa tới lượt của bạn.';
    if (currentTableCombo == null) {
      return 'Bạn đang cầm cái, không thể bỏ lượt.';
    }

    currentPlayer.hasPassed = true;
    _advanceTurn();
    return null;
  }

  void _advanceTurn() {
    final activeNotFinished =
        players.where((p) => !p.isFinished).toList();
    if (activeNotFinished.length <= 1) {
      _checkGameOver();
      return;
    }

    // Tìm người kế tiếp chưa bỏ lượt và chưa hết bài
    var nextIdx = (currentTurnIndex + 1) % players.length;
    var guard = 0;
    while (guard < players.length) {
      final candidate = players[nextIdx];
      // Nếu quay lại đúng người đánh cuối -> bắt đầu vòng mới!
      if (candidate.id == lastPlayedPlayerId) {
        _resetRound();
        if (!candidate.isFinished) {
          currentTurnIndex = nextIdx;
          return;
        }
      }
      if (!candidate.isFinished && !candidate.hasPassed) {
        currentTurnIndex = nextIdx;
        return;
      }
      nextIdx = (nextIdx + 1) % players.length;
      guard++;
    }

    // Nếu người đánh cuối vừa hết bài và tất cả đã bỏ lượt -> người kế tiếp còn bài mở vòng
    _resetRound();
    for (var step = 1; step <= players.length; step++) {
      final idx = (currentTurnIndex + step) % players.length;
      if (!players[idx].isFinished) {
        currentTurnIndex = idx;
        return;
      }
    }
  }

  void _resetRound() {
    currentTableCombo = null;
    lastPlayedPlayerId = null;
    roundHistory.clear();
    for (final p in players) {
      p.hasPassed = false;
    }
  }

  void _checkGameOver() {
    final remaining = players.where((p) => !p.isFinished).toList();
    if (remaining.length <= 1) {
      if (remaining.length == 1) {
        rankings.add(remaining.first.id);
      }
      if (rankings.isNotEmpty) {
        lastWinnerId = rankings.first;
      }
      isPlaying = false;
      isFirstGame = false;
      _settleScores();
    }
  }

  void _settleScores() {
    if (rankings.length < 2) return;
    final winner = players.firstWhere((p) => p.id == rankings.first);
    for (var i = 1; i < rankings.length; i++) {
      final loser = players.firstWhere((p) => p.id == rankings[i]);
      final penalty = betAmount * i;
      loser.score -= penalty;
      winner.score += penalty;
    }
  }
}
