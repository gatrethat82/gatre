import 'dart:io';

/// Script tự động tích hợp BleGattServerPlugin.swift, AppDelegate.swift và quyền CoreBluetooth
/// vào thư mục ios/ vừa được `flutter create . --platforms=ios` sinh ra (chạy trên macOS runner).
void main() {
  final runnerDir = Directory('ios/Runner');
  if (!runnerDir.existsSync()) {
    stderr.writeln('Không tìm thấy thư mục ios/Runner');
    exit(1);
  }

  // 1. Copy BleGattServerPlugin.swift vào ios/Runner/
  final pluginSrc = File('native/ios/BleGattServerPlugin.swift');
  File('ios/Runner/BleGattServerPlugin.swift')
      .writeAsStringSync(pluginSrc.readAsStringSync());

  // 2. Cập nhật AppDelegate.swift để đăng ký BleGattServerPlugin
  const appDelegateCode = '''import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var bleGattPlugin: BleGattServerPlugin?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let plugin = BleGattServerPlugin()
      plugin.register(with: controller.binaryMessenger)
      self.bleGattPlugin = plugin
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
''';
  File('ios/Runner/AppDelegate.swift').writeAsStringSync(appDelegateCode);

  // 3. Chèn quyền Bluetooth vào ios/Runner/Info.plist
  final plistFile = File('ios/Runner/Info.plist');
  var plist = plistFile.readAsStringSync();
  const btPlistEntries = '''
	<key>NSBluetoothAlwaysUsageDescription</key>
	<string>Ứng dụng cần quyền Bluetooth để tìm phòng và chơi Tiến Lên Miền Nam với 2-4 người ở gần.</string>
	<key>NSBluetoothPeripheralUsageDescription</key>
	<string>Ứng dụng cần quyền Bluetooth để mở phòng Host và kết nối với người chơi khác.</string>
	<key>UISupportedInterfaceOrientations</key>
	<array>
		<string>UIInterfaceOrientationLandscapeLeft</string>
		<string>UIInterfaceOrientationLandscapeRight</string>
	</array>
''';

  if (!plist.contains('NSBluetoothAlwaysUsageDescription')) {
    plist = plist.replaceFirst('<dict>', '<dict>\n$btPlistEntries');
    plistFile.writeAsStringSync(plist);
  }

  stdout.writeln('Đã cấu hình xong iOS Native CoreBluetooth GATT Server & Info.plist.');
}
