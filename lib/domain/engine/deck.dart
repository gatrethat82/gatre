import 'dart:math';
import '../models/card.dart';
import '../models/combo.dart';
import 'move_validator.dart';

class Deck {
  static List<PlayingCard> createStandard52() {
    final cards = <PlayingCard>[];
    for (final rank in Rank.values) {
      for (final suit in Suit.values) {
        cards.add(PlayingCard(rank, suit));
      }
    }
    return cards;
  }

  static List<List<PlayingCard>> deal({
    required int playerCount,
    Random? random,
  }) {
    assert(playerCount >= 2 && playerCount <= 4);
    final deck = createStandard52()..shuffle(random ?? Random());
    return List.generate(playerCount, (i) {
      final hand = deck.sublist(i * 13, (i + 1) * 13)..sort();
      return hand;
    });
  }
}

/// Hỗ trợ tìm tổ hợp gợi ý nhỏ nhất chặn được bài trên bàn.
class HintSolver {
  static List<List<PlayingCard>> findValidMoves({
    required List<PlayingCard> hand,
    required CardCombo? tableCombo,
  }) {
    final sorted = [...hand]..sort();
    final results = <List<PlayingCard>>[];

    // Nhóm theo rank
    final byRank = <Rank, List<PlayingCard>>{};
    for (final card in sorted) {
      byRank.putIfAbsent(card.rank, () => []).add(card);
    }

    void addIfValid(List<PlayingCard> candidateCards) {
      final combo = ComboDetector.detect(candidateCards);
      if (combo != null &&
          MoveValidator.canBeat(
            candidate: combo,
            currentTableCombo: tableCombo,
          )) {
        results.add(combo.cards);
      }
    }

    if (tableCombo == null) {
      // Mở vòng: gợi ý lá nhỏ nhất, đôi nhỏ nhất, hoặc sảnh nhỏ nhất
      for (final card in sorted) {
        addIfValid([card]);
      }
      for (final group in byRank.values) {
        if (group.length >= 2) addIfValid(group.sublist(0, 2));
        if (group.length >= 3) addIfValid(group.sublist(0, 3));
      }
      return results;
    }

    // 1. Cùng loại
    switch (tableCombo.type) {
      case ComboType.single:
        for (final card in sorted) {
          addIfValid([card]);
        }
        break;
      case ComboType.pair:
        for (final group in byRank.values) {
          if (group.length >= 2) {
            addIfValid([group[group.length - 2], group.last]);
          }
        }
        break;
      case ComboType.triple:
        for (final group in byRank.values) {
          if (group.length >= 3) addIfValid(group.sublist(0, 3));
        }
        break;
      case ComboType.fourOfAKind:
        for (final group in byRank.values) {
          if (group.length == 4) addIfValid(group);
        }
        break;
      case ComboType.straight:
        final len = tableCombo.length;
        for (var start = 0; start <= Rank.ace.weight - len + 1; start++) {
          final seq = <PlayingCard>[];
          var ok = true;
          for (var offset = 0; offset < len; offset++) {
            final r = Rank.values[start + offset];
            final bucket = byRank[r];
            if (bucket == null || bucket.isEmpty) {
              ok = false;
              break;
            }
            seq.add(offset == len - 1 ? bucket.last : bucket.first);
          }
          if (ok) addIfValid(seq);
        }
        break;
      case ComboType.consecutivePairs:
        _findConsecutivePairs(byRank, tableCombo.length, addIfValid);
        break;
    }

    // 2. Các bộ chặt đặc biệt (3 đôi thông, tứ quý, 4 đôi thông)
    if (tableCombo.isSingleTwo ||
        tableCombo.isPairOfTwos ||
        tableCombo.isThreeConsecutivePairs ||
        tableCombo.type == ComboType.fourOfAKind) {
      _findConsecutivePairs(byRank, 3, addIfValid);
      for (final group in byRank.values) {
        if (group.length == 4) addIfValid(group);
      }
      _findConsecutivePairs(byRank, 4, addIfValid);
    }

    return results;
  }

  static void _findConsecutivePairs(
    Map<Rank, List<PlayingCard>> byRank,
    int pairCount,
    void Function(List<PlayingCard>) onFound,
  ) {
    for (var start = 0; start <= Rank.ace.weight - pairCount + 1; start++) {
      final picked = <PlayingCard>[];
      var ok = true;
      for (var offset = 0; offset < pairCount; offset++) {
        final r = Rank.values[start + offset];
        final bucket = byRank[r];
        if (bucket == null || bucket.length < 2) {
          ok = false;
          break;
        }
        picked.addAll(
          offset == pairCount - 1
              ? [bucket[bucket.length - 2], bucket.last]
              : [bucket[0], bucket[1]],
        );
      }
      if (ok) onFound(picked);
    }
  }
}
