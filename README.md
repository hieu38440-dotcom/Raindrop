# RainDrops

Hiệu ứng giọt mưa phủ lên màn hình, dạng dylib iOS arm64 (iOS 14+).

## Build trên GitHub
1. Tạo repo mới, tải toàn bộ nội dung thư mục này lên (gồm cả `.github`).
2. Mở tab **Actions** > **Build dylib**, chờ chạy xong.
3. Tải artifact **RainDrops**.

## Dùng
Chèn `RainDrops.dylib` vào IPA bằng công cụ sideload của bạn (ví dụ Sideloadly) rồi ký lại.

## Giới hạn
Lớp phủ vẽ trên toàn màn hình, không bám vào kính xe và không khúc xạ hình game.
