enum Suit {
  spades(0, '♠', false),
  clubs(1, '♣', false),
  diamonds(2, '♦', true),
  hearts(3, '♥', true);

  final int weight;
  final String symbol;
  final bool isRed;

  const Suit(this.weight, this.symbol, this.isRed);
}

enum Rank {
  three(0, '3'),
  four(1, '4'),
  five(2, '5'),
  six(3, '6'),
  seven(4, '7'),
  eight(5, '8'),
  nine(6, '9'),
  ten(7, '10'),
  jack(8, 'J'),
  queen(9, 'Q'),
  king(10, 'K'),
  ace(11, 'A'),
  two(12, '2');

  final int weight;
  final String label;

  const Rank(this.weight, this.label);
}

class PlayingCard implements Comparable<PlayingCard> {
  final Rank rank;
  final Suit suit;

  const PlayingCard(this.rank, this.suit);

  /// Giá trị so sánh duy nhất từ 0 (3♠) đến 51 (2♥)
  int get power => rank.weight * 4 + suit.weight;

  String get id => '${rank.name}_${suit.name}';

  String get display => '${rank.label}${suit.symbol}';

  Map<String, dynamic> toJson() => {
        'r': rank.index,
        's': suit.index,
      };

  factory PlayingCard.fromJson(Map<String, dynamic> json) {
    return PlayingCard(
      Rank.values[json['r'] as int],
      Suit.values[json['s'] as int],
    );
  }

  @override
  int compareTo(PlayingCard other) => power.compareTo(other.power);

  @override
  bool operator ==(Object other) =>
      other is PlayingCard && rank == other.rank && suit == other.suit;

  @override
  int get hashCode => Object.hash(rank, suit);

  @override
  String toString() => display;
}
