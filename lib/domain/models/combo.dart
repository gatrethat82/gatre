import 'card.dart';

enum ComboType {
  single,           // Rác (1 lá)
  pair,             // Đôi (2 lá)
  triple,           // Sám cô (3 lá)
  straight,         // Sảnh (>= 3 lá liên tiếp, không chứa 2)
  fourOfAKind,      // Tứ quý (4 lá cùng giá trị)
  consecutivePairs, // Đôi thông (3 hoặc 4 đôi liên tiếp, không chứa 2)
}

class CardCombo {
  final ComboType type;
  final List<PlayingCard> cards;

  /// Lá bài mạnh nhất đại diện để so sánh cùng loại
  final PlayingCard highestCard;

  /// Độ dài sảnh (số lá) hoặc số đôi của đôi thông (3 hoặc 4)
  final int length;

  const CardCombo({
    required this.type,
    required this.cards,
    required this.highestCard,
    required this.length,
  });

  bool get isSingleTwo =>
      type == ComboType.single && highestCard.rank == Rank.two;

  bool get isPairOfTwos =>
      type == ComboType.pair && highestCard.rank == Rank.two;

  bool get isThreeConsecutivePairs =>
      type == ComboType.consecutivePairs && length == 3;

  bool get isFourConsecutivePairs =>
      type == ComboType.consecutivePairs && length == 4;

  Map<String, dynamic> toJson() => {
        'type': type.index,
        'cards': cards.map((c) => c.toJson()).toList(),
      };
}
