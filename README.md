# Dropzone Battle Royale — Hub cho Delta Executor

Script hỗ trợ chơi **Dropzone Battle Royale** (Roblox), viết riêng cho **Delta Executor** (mobile / PC).

## Chức năng

| Chức năng | Mô tả |
|---|---|
| ESP người | Khung viền + tên + thanh máu + khoảng cách |
| Khung xương | Vẽ xương nhân vật đối thủ |
| ESP đồ vật | Đánh dấu vật phẩm / loot quanh người |
| Tracer | Vẽ đường chỉ tới mục tiêu |
| Aimbot | Ngắm tự động, chọn đích gần tâm ngắm nhất trong FOV |
| Triggerbot | Tự bắn khi tâm ngắm nằm trên địch |
| Magic Bullet | Hook `FireServer` để sửa tham số khi bắn |
| Magic Multi | Một phát dính nhiều mục tiêu |
| Speed / Jump / AntiAFK | Hỗ trợ di chuyển |
| TP tới địch | Dịch chuyển tới mục tiêu đang chọn |
| Quét tên object gần | Liệt kê tên RemoteEvent / đồ vật thật của game để chỉnh Config |

## Cách dùng

1. Mở **Delta** → attach vào Roblox.
2. Dán toàn bộ nội dung `Dropzone_Hub_Delta.lua` vào ô executor → **Execute**.
3. Bấm nút tròn **DZ** (hoặc phím `RightShift`) để ẩn/hiện menu.
4. Bật/tắt từng chức năng trong menu.

## Lưu ý

- **Magic Bullet** hoạt động bằng cách sửa tham số `RemoteEvent` lúc bắn (`FireServer`).
  Nếu game kiểm tra trúng đích hoàn toàn phía server thì nó có thể không ăn — khi đó bật **Triggerbot + Aimbot** là chắc nhất.
- Nếu Magic Bullet không khớp, bật **"quét tên object gần"** trong menu để xem tên RemoteEvent / đồ vật thật của game,
  rồi sửa danh sách từ khoá trong phần `Config ở đầu file.

## Miễn trừ

Script chỉ dùng cho mục đích học tập / nghiên cứu. Tự chịu trách nhiệm khi sử dụng trong game.
