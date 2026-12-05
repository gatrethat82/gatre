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

  // 4. Đảm bảo Podfile bật iOS 13.0 và macro PERMISSION_BLUETOOTH=1 cho permission_handler
  final podfile = File('ios/Podfile');
  if (podfile.existsSync()) {
    var podContent = podfile.readAsStringSync();
    podContent = podContent.replaceFirst(
      RegExp(r"#?\s*platform\s+:ios,\s*'[^']+'"),
      "platform :ios, '13.0'",
    );
    if (!podContent.contains('PERMISSION_BLUETOOTH=1')) {
      podContent = podContent.replaceFirst(
        'flutter_additional_ios_build_settings(target)',
        '''flutter_additional_ios_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0'
      config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= [
        '\$(inherited)',
        'PERMISSION_BLUETOOTH=1',
      ]
    end''',
      );
    }
    podfile.writeAsStringSync(podContent);
  }

  stdout.writeln('Đã cấu hình xong iOS Native CoreBluetooth GATT Server, Info.plist & Podfile.');
}
