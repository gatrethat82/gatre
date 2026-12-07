import 'dart:io';

/// Script tự động tích hợp BleGattServerPlugin.kt, MainActivity.kt và quyền Bluetooth
/// vào thư mục android/ vừa được `flutter create . --platforms=android` sinh ra.
void main() {
  final kotlinRoot = Directory('android/app/src/main/kotlin');
  if (!kotlinRoot.existsSync()) {
    stderr.writeln('Không tìm thấy thư mục android/app/src/main/kotlin');
    exit(1);
  }

  // 1. Tìm file MainActivity.kt do Flutter sinh ra để lấy đúng đường dẫn & package name
  File? mainActivityFile;
  for (final entity in kotlinRoot.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('MainActivity.kt')) {
      mainActivityFile = entity;
      break;
    }
  }
  if (mainActivityFile == null) {
    stderr.writeln('Không tìm thấy MainActivity.kt');
    exit(1);
  }

  final originalMain = mainActivityFile.readAsStringSync();
  final pkgMatch = RegExp(r'^package\s+([^\s]+)', multiLine: true).firstMatch(originalMain);
  final packageName = pkgMatch?.group(1) ?? 'com.tienlen.tien_len_bluetooth';
  final targetDir = mainActivityFile.parent;

  // 2. Copy BleGattServerPlugin.kt và đồng bộ dòng package
  final pluginSrc = File('native/android/BleGattServerPlugin.kt');
  var pluginCode = pluginSrc.readAsStringSync();
  pluginCode = pluginCode.replaceFirst(
    RegExp(r'^package\s+[^\s]+', multiLine: true),
    'package $packageName',
  );
  File('${targetDir.path}/BleGattServerPlugin.kt').writeAsStringSync(pluginCode);

  // 3. Cập nhật MainActivity.kt để đăng ký BleGattServerPlugin
  final newMainCode = '''package $packageName

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var gattServerPlugin: BleGattServerPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gattServerPlugin = BleGattServerPlugin(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger
        )
    }

    override fun onDestroy() {
        gattServerPlugin?.stopGattServer()
        super.onDestroy()
    }
}
''';
  mainActivityFile.writeAsStringSync(newMainCode);

  // 4. Chèn đầy đủ quyền Bluetooth BLE (Android <= 11 và Android 12+) vào AndroidManifest.xml
  final manifestFile = File('android/app/src/main/AndroidManifest.xml');
  var manifest = manifestFile.readAsStringSync();
  const permissionsBlock = '''
    <!-- Quyền Internet để chơi Online 2-4 người qua mã phòng -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <!-- Quyền Bluetooth BLE cho Android <= 11 -->
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30" />
    <!-- Quyền Bluetooth BLE cho Android 12+ -->
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH_ADVERTISE" />
    <uses-feature android:name="android.hardware.bluetooth_le" android:required="true" />
''';

  if (!manifest.contains('android.permission.INTERNET')) {
    manifest = manifest.replaceFirst(
      '<application',
      '$permissionsBlock\n    <application',
    );
    manifestFile.writeAsStringSync(manifest);
  }

  // 5. Tắt lintVitalAnalyzeRelease để tránh bug NoSuchMethodError (List.removeLast) của AGP Lint trên JDK 17
  final rootBuildGradle = File('android/build.gradle.kts');
  if (rootBuildGradle.existsSync()) {
    var rootGradleText = rootBuildGradle.readAsStringSync();
    if (!rootGradleText.contains('lintVitalAnalyzeRelease')) {
      rootGradleText += '''

subprojects {
    tasks.matching { it.name.contains("lintVital", ignoreCase = true) }.configureEach {
        enabled = false
    }
}
''';
      rootBuildGradle.writeAsStringSync(rootGradleText);
    }
  }

  stdout.writeln('Đã cấu hình xong Android Native BLE GATT Server (package: $packageName).');
}
