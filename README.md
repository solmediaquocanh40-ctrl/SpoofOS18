# SpoofOS18 (Rootless iOS 15 - 16.x)

Tweak giả lập phiên bản iOS (`17.0` → `18.3`, mặc định `18.0` / Build `22A3354`) theo từng ứng dụng/game được chọn, tích hợp danh sách ứng dụng tự quét và log chẩn đoán trong Cài đặt.

## Cấu trúc thư mục
- `Makefile`, `Tweak.x`, `SpoofOS18.plist`, `control`: Mã nguồn tweak chính (hỗ trợ nạp cấu hình vào RAM tại `%ctor` để tương thích khi bật `vnodebypass` sau lúc mở app).
- `SpoofOS18Prefs/`: Preference Bundle tiếng Việt tích hợp danh sách ứng dụng tự quét (`LSApplicationWorkspace`) và trình xem/copy/chia sẻ log từ sandbox.
- `.github/workflows/build.yml`: Workflow GitHub Actions tự động đóng gói file `.deb` rootless (`iphoneos-arm64`).

## Cách build
1. Đưa toàn bộ nội dung bên trong thư mục `SpoofOS18/` lên GitHub repository (đảm bảo file `Makefile` và thư mục `.github/` nằm ở thư mục gốc của repo).
2. Vào tab **Actions** → chạy workflow **Build SpoofOS18 Rootless DEB** → tải file `.deb` ở mục **Artifacts**.
3. Nếu build trực tiếp trên máy đã cài Theos: chạy `make clean package FINALPACKAGE=1`.
