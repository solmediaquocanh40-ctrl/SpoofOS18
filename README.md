# SpoofOS18 v1.0.7 (v13 Diagnostic Build)

Tweak giả lập phiên bản iOS (`17.0` → `18.3`, mặc định `18.0` / Build `22A3354`) kèm chẩn đoán đầy đủ tầng C & Objective-C:
- `uname.release` & `uname.version` (chuỗi `Darwin Kernel Version ...`).
- `sysctl` & `sysctlbyname`: `kern.osversion`, `kern.osrelease`, `kern.version`, `kern.osproductversion`.
- Redirect an toàn `/System/Library/CoreServices/SystemVersion.plist` ở tầng `fopen`, `open`, `openat`, `stat`, `access` sang file plist giả trong `NSTemporaryDirectory()` của sandbox app.
- Log tên các `sysctl` và `objc_getClass` / `NSClassFromString` liên quan đến kiểm tra OS để bắt chính xác điểm app chặn.
