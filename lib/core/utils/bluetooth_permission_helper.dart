import 'dart:io';
import 'package:permission_handler/permission_handler.dart';

/// Hỗ trợ xin đầy đủ quyền Bluetooth cho Android 12+, Android <= 11 và iOS.
class BluetoothPermissionHelper {
  static Future<bool> requestAll() async {
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.bluetoothAdvertise,
        Permission.locationWhenInUse, // Cần cho Android <= 11 khi scan BLE
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
      final connectOk =
          statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      final advertiseOk =
          statuses[Permission.bluetoothAdvertise]?.isGranted ?? false;
      final locOk =
          statuses[Permission.locationWhenInUse]?.isGranted ?? false;

      // Trên Android 12+ cần 3 quyền BLE; trên Android <= 11 cần Location
      return (scanOk && connectOk && advertiseOk) || locOk;
    }

    if (Platform.isIOS) {
      final status = await Permission.bluetooth.request();
      return status.isGranted;
    }

    return true;
  }
}
