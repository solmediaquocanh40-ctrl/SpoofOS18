# SpoofOS18 v1.0.5 (Rootless iOS 15 - 16.x | arm64 & arm64e)

Tweak giả lập phiên bản iOS (`17.0` → `18.3`, mặc định `18.0` / Build `22A3354`) theo từng ứng dụng/game được chọn.
- Hỗ trợ kiến trúc kép `arm64` + `arm64e`.
- Giao diện Cài đặt tiếng Việt chuẩn `PSViewController` kèm tự quét app và thêm Bundle ID thủ công.
- Nạp cấu hình tĩnh vào RAM tại `%ctor`, chống văng app ngân hàng (loại bỏ hook `fopen` và chống đệ quy `NSBundle`).
- Cầu nối thu thập log xuyên sandbox qua `SpringBoard`.
