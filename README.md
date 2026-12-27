# KOBALT HUB chỉ dành cho pc

ESP / Chams / Item ESP / Vehicle ESP / Aim Assist / Trigger Bot / Colors cho **KOBALT (Match) / DROPZONE** (universe `10769850944`, place `116409709288055`). Script độc lập, chạy riêng hoặc chạy chung client với `KobaltSkinChanger.luau` không đụng nhau (phím menu, cursor key, file config riêng).

| Mục | Giá trị |
|---|---|
| File | `KobaltHub.luau` |
| Phím menu | `RightCtrl` |
| Cursor key | `KobaltMenu` |
| Config | `KobaltHub_config.json` |

---

## Cài đặt

1. Chạy trực tiếp bằng raw URL (không cần chép file), hoặc chép `KobaltHub.luau` vào executor workspace (`workspace/`) nếu muốn chạy local.
2. Dán lệnh loadstring vào executor trong game:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/leduymanh678/Dropzone-Hub-Delta/refs/heads/main/Dropzone.lua", true))()
```

3. Script tự đăng ký `queue_on_teleport` để tự chạy lại sau mỗi lần teleport (lobby <-> match) — chạy từ file local hay từ raw URL GitHub đều được: khi không thấy file local, script tự xếp lại lệnh `loadstring(game:HttpGet(url))()` vào hàng đợi teleport. Chạy lại script bằng cùng lệnh sẽ tự dọn bản cũ trước khi nạp bản mới.
4. Mở menu trong game bằng `RightCtrl`; kéo thanh tiêu đề để dời menu, kéo slider để chỉnh.
5. Config tự lưu trong executor workspace dưới dạng JSON.

---

## Chức năng

### Visuals
- **ESP Master** + bật/tắt từng thành phần: Boxes, Health Bars, Skeleton, Names, Distance, Tracers, Head Dot.
- **Visibility Check**: xanh = lộ diện (exposed), đỏ = bị che (occluded).
- **Team Check**, **Max Distance (m)** 50–1000 m.
- **Chams**: tô kín từng bộ phận đối phương (đầu, thân, tay, chân) bằng quad mờ dưới lớp ESP.
  - **Through Walls** bật/tắt xuyên tường.
  - **Cham Transparency** 0.1–0.9.
  - Màu Chams riêng (exposed / occluded), chỉnh ở tab Colors.
  - Chams chạy độc lập kể cả khi ESP Master tắt; dùng chung Team Check và Max Distance.

### Items
- **Item ESP** với 7 nhóm bật/tắt riêng: Weapons, Ammo, Attachments, Armor & Backpacks, Medical, Throwables, Other.
- **Max Distance (m)** 10–300 m.

### Vehicles
- **Vehicle ESP**: vàng = có người lái, xanh lá = trống, đỏ = đã phá.
- **Show Driver**, **Health Bars**, **Max Distance (m)** 50–1000 m.

### Aim
- **Aim Assist** chỉ điều khiển chuột gốc (mouse-only), dùng đúng độ nhạy và InvertY của game.
- **Aim Key**: `Hold RMB`, `Toggle RMB`, `Always`.
- **Smoothness** 0.05–1.0, **FOV Radius** 20–400 px, **Max Distance** 50–1000 m.
- **Target Part**: Head, Torso, Root, Left Arm, Right Arm, Left Leg, Right Leg, Auto.
- **Priority**: Crosshair, Distance, Lowest Health.
- **Sticky Target** giữ mục tiêu đang khóa.
- **Prediction** + **Bullet Speed (m/s)** 300–1000; **Bullet Drop Helper** + **Drop Multiplier** 0.5–3.0 (bù đạn rơi theo gravity của game).
- **Wall Check**, **Team Check**, **3rd Person Mode**, **Ignore ForceField**, **Require Focus**.
- **FOV Circle** và đường chỉ mục tiêu.
- **Trigger Bot**: bán kính 1–30, delay 0–300 ms, tùy chọn **Only With Aim Key**, cooldown; bắn bằng mouse1 gốc.

### Colors
- Toàn bộ màu overlay và màu giao diện chỉnh trực tiếp bằng slider R / G / B (hex `#RRGGBB`), cập nhật live trong lúc kéo.
- Màu cho ESP, Chams, Item theo từng nhóm, Vehicle, Aim (FOV ring, line, dot) và UI.

### Config
- **Save Config / Load Config / Reset Defaults**.
- Lưu mọi thiết lập kể cả toàn bộ bảng màu vào `KobaltHub_config.json`.

### Kỹ thuật
- Overlay read-only: Drawing objects + ScreenGui đặt dưới `gethui()`. Không fire remote, không ghi gì vào DataModel.
- Dùng `CameraClientService.setCursorUnlocked("KobaltMenu")` để mở khóa chuột native; đọc sensitivity/InvertY từ `SettingsClientService`.
- Teardown sạch khi reload hoặc `cleanup()`.

---

## API `getgenv().KobaltHub`

`cfg`, `setMenu(open, tab)`, `toggleMenu()`, `setTab(tab)`, `getActiveTab()`, `clickAt(x, y)`, `getPanelPos()`, `setPanelPos(x, y)`, `layout()`, `saveConfig()`, `loadConfig()`, `resetConfig()`, `isMenuOpen()`, `state()`, `cleanup()`.

---

## Thư mục

```
workspace/
├── KobaltHub.luau
└── KobaltHub_config.json   (tự tạo khi lưu)
```
