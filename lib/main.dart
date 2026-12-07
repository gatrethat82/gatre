import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'presentation/screens/bluetooth_lobby_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const TienLenApp());
}

class TienLenApp extends StatelessWidget {
  const TienLenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tiến Lên Miền Nam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const ModeSelectorHome(),
    );
  }
}

/// Màn hình chính cho phép chọn:
/// 1. Chơi Online / 1 mình (Web Game đầy đủ hiệu ứng Bom, 3♠ x2, Tới trắng, 100đ)
/// 2. Chơi Offline qua Bluetooth BLE (2-4 máy không cần Internet)
class ModeSelectorHome extends StatelessWidget {
  const ModeSelectorHome({super.key});

  @override
  Widget build(BuildContext context) {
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
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '🃏 TIẾN LÊN MIỀN NAM',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFE082),
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Hỗ trợ 2–4 người chơi • Online (Wi-Fi/4G) & Offline (Bluetooth BLE)',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const WebGameShellScreen()),
                      ),
                      icon: const Icon(Icons.public, size: 22),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        child: Text(
                          'Chơi Online / 1 mình',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D32),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BluetoothLobbyScreen(
                            onOpenDemoTable: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const WebGameShellScreen()),
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.bluetooth, size: 22),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        child: Text(
                          'Chơi Offline qua Bluetooth',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1565C0),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WebGameShellScreen extends StatefulWidget {
  const WebGameShellScreen({super.key});

  @override
  State<WebGameShellScreen> createState() => _WebGameShellScreenState();
}

class _WebGameShellScreenState extends State<WebGameShellScreen> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF061B10))
      ..loadFlutterAsset('web_game/index.html');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF061B10),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          Positioned(
            left: 8,
            bottom: 8,
            child: Opacity(
              opacity: 0.55,
              child: IconButton(
                tooltip: 'Về màn hình chọn Online / Bluetooth',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new, size: 16, color: Colors.white),
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
