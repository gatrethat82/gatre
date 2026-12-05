# Tiến Lên Miền Nam qua Bluetooth (Flutter)

Ứng dụng chơi **Tiến Lên Miền Nam** qua Bluetooth (BLE GATT) cho **2–4 người chơi thật** (Android & iOS), kèm bản **Web Mobile Demo** chạy ngay trên trình duyệt.

---

## 1. Cách lấy file cài đặt `.apk` miễn phí qua GitHub Actions (không cần cài Flutter/Android SDK)

1. Tạo một repository mới (Public hoặc Private đều được) trên [GitHub](https://github.com/new), ví dụ: `tien-len-bluetooth`.
2. Đẩy toàn bộ thư mục `tien_len_bluetooth` lên nhánh `main`:
   ```bash
   cd tien_len_bluetooth
   git init
   git add .
   git commit -m "Khoi tao app Tien Len Bluetooth"
   git branch -M main
   git remote add origin https://github.com/<ten-tai-khoan>/tien-len-bluetooth.git
   git push -u origin main
   ```
3. Mở tab **Actions** trên GitHub → chọn workflow **Build Android APK** (tự động chạy sau ~3–5 phút) → kéo xuống mục **Artifacts** → bấm tải **`tien-len-bluetooth-apk`** → giải nén lấy **`app-release.apk`** chép sang điện thoại Android và cài đặt!

---

## 2. Chơi thử ngay bản Web Mobile Demo
- Mở file `demo/index.html` trực tiếp trên trình duyệt, hoặc chạy:
  ```bash
  node demo/server.js
  ```
- Tính năng đã có trên bản Demo:
  - Giao diện bàn nỉ xanh ngang/dọc tràn màn hình mobile, hỗ trợ vuốt chọn nhiều lá bài.
  - Đồng hồ suy nghĩ **45 giây/lượt**, cảnh báo to nhấp nháy ở góc trên trái trong **10 giây cuối**.
  - Hiệu ứng **Bom nổ + Nứt màn hình + Rung + Âm thanh** tăng dần 4 cấp khi chặt heo / chồng chặt heo.
  - **Bảng tính điểm từng trận & Tổng hợp đến 100 điểm** (1 lá = +1đ, 2 đen = ±2đ, 2 đỏ = ±4đ, 3ĐT = ±6đ, Tứ quý = ±8đ, 4ĐT = ±10đ, cộng dồn khi chồng chặt, đút `3♠` cuối đối phương ×2 điểm).

---

## 3. Cấu trúc mã nguồn dự án
- `lib/domain/` — Game Engine Tiến Lên Miền Nam thuần Dart.
- `lib/network/` — Giao thức JSON, phân mảnh/ghép gói MTU (`BlePacketFramer`, `BlePacketAssembler`), `BleTransport`, `HostSession`, `ClientSession`.
- `lib/presentation/` — Màn hình Lobby Bluetooth (`bluetooth_lobby_screen.dart`) và bàn chơi (`main.dart`).
- `native/android/BleGattServerPlugin.kt` — Native Android BLE GATT Server + Advertiser (tối đa 3 Client = 4 người).
- `native/ios/BleGattServerPlugin.swift` — Native iOS CoreBluetooth Peripheral Manager.
- `.github/workflows/build_apk.yml` — Tự động build `app-release.apk` trên GitHub Actions.
