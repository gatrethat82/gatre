import '../models/card.dart';
import '../models/combo.dart';

/// Nhận diện tổ hợp bài hợp lệ theo luật Tiến Lên Miền Nam.
class ComboDetector {
  static CardCombo? detect(List<PlayingCard> input) {
    if (input.isEmpty) return null;
    final cards = [...input]..sort();
    final n = cards.length;

    if (n == 1) {
      return CardCombo(
        type: ComboType.single,
        cards: cards,
        highestCard: cards.first,
        length: 1,
      );
    }

    if (n == 2 && cards[0].rank == cards[1].rank) {
      return CardCombo(
        type: ComboType.pair,
        cards: cards,
        highestCard: cards.last,
        length: 2,
      );
    }

    if (n == 3 &&
        cards[0].rank == cards[1].rank &&
        cards[1].rank == cards[2].rank) {
      return CardCombo(
        type: ComboType.triple,
        cards: cards,
        highestCard: cards.last,
        length: 3,
      );
    }

    if (n == 4 &&
        cards.every((c) => c.rank == cards.first.rank)) {
      return CardCombo(
        type: ComboType.fourOfAKind,
        cards: cards,
        highestCard: cards.last,
        length: 4,
      );
    }

    // Kiểm tra Sảnh (>= 3 lá liên tiếp, không chứa 2)
    if (n >= 3 && _isStraight(cards)) {
      return CardCombo(
        type: ComboType.straight,
        cards: cards,
        highestCard: cards.last,
        length: n,
      );
    }

    // Kiểm tra Đôi thông (>= 3 đôi liên tiếp, không chứa 2)
    if (n >= 6 && n.isEven && _isConsecutivePairs(cards)) {
      return CardCombo(
        type: ComboType.consecutivePairs,
        cards: cards,
        highestCard: cards.last,
        length: n ~/ 2,
      );
    }

    return null;
  }

  static bool _isStraight(List<PlayingCard> sorted) {
    if (sorted.any((c) => c.rank == Rank.two)) return false;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i].rank.weight != sorted[i - 1].rank.weight + 1) {
        return false;
      }
    }
    return true;
  }

  static bool _isConsecutivePairs(List<PlayingCard> sorted) {
    if (sorted.any((c) => c.rank == Rank.two)) return false;
    for (var i = 0; i < sorted.length; i += 2) {
      if (sorted[i].rank != sorted[i + 1].rank) return false;
      if (i > 0 &&
          sorted[i].rank.weight != sorted[i - 2].rank.weight + 1) {
        return false;
      }
    }
    return true;
  }
}

/// Kiểm tra tính hợp lệ của nước đánh và các trường hợp chặt heo / chặt hàng.
class MoveValidator {
  static bool canBeat({
    required CardCombo candidate,
    required CardCombo? currentTableCombo,
  }) {
    // Mở vòng mới: bất kỳ tổ hợp hợp lệ nào đều đánh được
    if (currentTableCombo == null) return true;

    // 1. Cùng loại & cùng độ dài -> so sánh lá lớn nhất
    if (candidate.type == currentTableCombo.type &&
        candidate.length == currentTableCombo.length) {
      return candidate.highestCard.power > currentTableCombo.highestCard.power;
    }

    // 2. Luật chặt Heo & Chặt Hàng (Tiến Lên Miền Nam)
    // 3 đôi thông chặt 1 lá 2
    if (candidate.isThreeConsecutivePairs && currentTableCombo.isSingleTwo) {
      return true;
    }

    // Tứ quý chặt: 1 lá 2, đôi 2, hoặc 3 đôi thông
    if (candidate.type == ComboType.fourOfAKind) {
      if (currentTableCombo.isSingleTwo ||
          currentTableCombo.isPairOfTwos ||
          currentTableCombo.isThreeConsecutivePairs) {
        return true;
      }
    }

    // 4 đôi thông chặt: 1 lá 2, đôi 2, 3 đôi thông, hoặc tứ quý
    if (candidate.isFourConsecutivePairs) {
      if (currentTableCombo.isSingleTwo ||
          currentTableCombo.isPairOfTwos ||
          currentTableCombo.isThreeConsecutivePairs ||
          currentTableCombo.type == ComboType.fourOfAKind) {
        return true;
      }
    }

    return false;
  }

  /// Kiểm tra nhanh có phải nước "chặt đặc biệt" để hiện hiệu ứng trên bàn
  static String? specialEffectLabel({
    required CardCombo candidate,
    required CardCombo? currentTableCombo,
  }) {
    if (currentTableCombo == null) return null;
    if ((currentTableCombo.isSingleTwo || currentTableCombo.isPairOfTwos) &&
        (candidate.type == ComboType.fourOfAKind ||
            candidate.type == ComboType.consecutivePairs)) {
      return 'CHẶT HEO!';
    }
    if (candidate.type == ComboType.fourOfAKind &&
        currentTableCombo.isThreeConsecutivePairs) {
      return 'TỨ QUÝ CHẶT 3 ĐÔI THÔNG!';
    }
    if (candidate.isFourConsecutivePairs &&
        currentTableCombo.type == ComboType.fourOfAKind) {
      return '4 ĐÔI THÔNG CHẶT TỨ QUÝ!';
    }
    return null;
  }
}
