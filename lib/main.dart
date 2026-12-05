import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'domain/engine/deck.dart';
import 'domain/engine/game_engine.dart';
import 'domain/engine/move_validator.dart';
import 'domain/models/card.dart';
import 'presentation/screens/bluetooth_lobby_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const TienLenBluetoothApp());
}

class TienLenBluetoothApp extends StatelessWidget {
  const TienLenBluetoothApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tiến Lên Bluetooth',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Builder(
        builder: (context) => BluetoothLobbyScreen(
          onOpenDemoTable: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const GameTableScreen()),
          ),
        ),
      ),
    );
  }
}

class GameTableScreen extends StatefulWidget {
  const GameTableScreen({super.key});

  @override
  State<GameTableScreen> createState() => _GameTableScreenState();
}

class _GameTableScreenState extends State<GameTableScreen> {
  late TienLenGameEngine engine;
  final Set<PlayingCard> selectedCards = {};
  int hintIndex = 0;

  @override
  void initState() {
    super.initState();
    engine = TienLenGameEngine(
      players: [
        PlayerSeat(id: 'p1', name: 'Player', score: 50000),
        PlayerSeat(id: 'p2', name: 'Huế', score: 292000),
        PlayerSeat(id: 'p3', name: 'Thôi', score: 352000),
      ],
      betAmount: 2000,
    )..startNewGame();
  }

  bool get _canPlaySelected {
    final combo = ComboDetector.detect(selectedCards.toList());
    if (combo == null) return false;
    return MoveValidator.canBeat(
      candidate: combo,
      currentTableCombo: engine.currentTableCombo,
    );
  }

  void _onHint() {
    final hints = HintSolver.findValidMoves(
      hand: engine.currentPlayer.hand,
      tableCombo: engine.currentTableCombo,
    );
    if (hints.isEmpty) return;
    setState(() {
      selectedCards
        ..clear()
        ..addAll(hints[hintIndex % hints.length]);
      hintIndex++;
    });
  }

  void _onPlay() {
    final err = engine.playCards(engine.currentPlayer.id, selectedCards.toList());
    if (err == null) {
      setState(() {
        selectedCards.clear();
        hintIndex = 0;
      });
    }
  }

  void _onPass() {
    final err = engine.passTurn(engine.currentPlayer.id);
    if (err == null) {
      setState(() {
        selectedCards.clear();
        hintIndex = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = engine.players.first;
    final isMyTurn = engine.currentPlayer.id == me.id;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.9,
            colors: [Color(0xFF237A4B), Color(0xFF0E472A), Color(0xFF072918)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Góc trên trái: Thông tin phòng
              Positioned(
                top: 12,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFD4AF37)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Phòng : 131305', style: TextStyle(color: Color(0xFFFFE082), fontSize: 12)),
                      Text('Cược : 2.000', style: TextStyle(color: Color(0xFFFFE082), fontSize: 12)),
                    ],
                  ),
                ),
              ),
              // Giữa bàn: Bài vừa đánh
              Center(
                child: engine.currentTableCombo == null
                    ? const Text('Vòng mới — Đánh bài!', style: TextStyle(color: Colors.white54))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: engine.currentTableCombo!.cards
                            .map((c) => _MiniCardWidget(card: c))
                            .toList(),
                      ),
              ),
              // Dưới cùng: Nút hành động + Bài trên tay
              Positioned(
                left: 16,
                right: 16,
                bottom: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ElevatedButton(
                          onPressed: isMyTurn && engine.currentTableCombo != null ? _onPass : null,
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC62828)),
                          child: const Text('BỎ LƯỢT', style: TextStyle(color: Colors.white)),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: isMyTurn ? _onHint : null,
                          child: const Text('GỢI Ý'),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          onPressed: isMyTurn && _canPlaySelected ? _onPlay : null,
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2E7D32)),
                          child: const Text('ĐÁNH BÀI', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 92,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        shrinkWrap: true,
                        children: me.hand.map((card) {
                          final isSelected = selectedCards.contains(card);
                          return GestureDetector(
                            onTap: () => setState(() {
                              if (isSelected) {
                                selectedCards.remove(card);
                              } else {
                                selectedCards.add(card);
                              }
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              margin: EdgeInsets.only(
                                right: 4,
                                top: isSelected ? 0 : 14,
                                bottom: isSelected ? 14 : 0,
                              ),
                              child: _MiniCardWidget(card: card, large: true),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniCardWidget extends StatelessWidget {
  final PlayingCard card;
  final bool large;

  const _MiniCardWidget({required this.card, this.large = false});

  @override
  Widget build(BuildContext context) {
    final color = card.suit.isRed ? const Color(0xFFD32F2F) : const Color(0xFF1A1A1A);
    return Container(
      width: large ? 54 : 44,
      height: large ? 76 : 62,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.black26),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2))],
      ),
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${card.rank.label}\n${card.suit.symbol}',
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: large ? 13 : 11, height: 1.0),
          ),
        ],
      ),
    );
  }
}
