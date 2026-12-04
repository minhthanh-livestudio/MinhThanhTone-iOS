# Hướng dẫn Build & Cài **MT Karaoke Tone (MinhThanhTone)** lên iPhone từ Windows

## 1. App có những tính năng gì?
- **Tab `YouTube Tone`:** Mở YouTube ngay trong app, tìm bài hát karaoke hoặc dán link YouTube, sau đó kéo thanh **Nâng / Hạ Tone từ `-12` đến `+12` bán cung (bước `0.5`)** theo thời gian thực mà **không bị nhanh hay chậm nhạc**. Có thêm nút **Chỉnh tốc độ (Tempo `0.50x` – `1.50x`)**, tự giữ màn hình phát trong app (`playsinline`), và phát nền khi tắt màn hình.
- **Tab `Nhạc Beat`:** Chọn trực tiếp file Beat `.mp3`, `.m4a`, `.wav` từ mục *Tệp (Files)* trên iPhone để nâng hạ tone bằng bộ xử lý gốc của Apple (`AVAudioUnitTimePitch`), âm thanh cực sạch.
- **Tab `Bài Tủ`:** Bấm **Lưu Tone** ngay khi đang mở video YouTube để app ghi nhớ tone hợp giọng của bạn. Lần sau mở lại bài đó, app sẽ **tự động nạp đúng tone đã lưu**.

---

## 2. Cách xuất file `.ipa` tự động (không cần máy Mac)
Vì Apple bắt buộc dùng Xcode trên macOS để biên dịch app iOS, dự án đã được cấu hình sẵn file `.github/workflows/build-ipa.yml` để nhờ máy Mac miễn phí của **GitHub Actions** biên dịch tự động thành `MinhThanhTone_unsigned.ipa`.

Mở PowerShell trong thư mục dự án và chạy:
```powershell
.\build_ipa_cloud.ps1
```
*(Lần đầu chạy, GitHub CLI sẽ mở trình duyệt hỏi bạn bấm xác nhận cấp quyền `workflow` cho tài khoản `MinhThanh886`. Sau khoảng 2–3 phút build xong, file `dist\MinhThanhTone_unsigned.ipa` sẽ tự tải về máy Windows của bạn.)*

---

## 3. Cách cài file `MinhThanhTone_unsigned.ipa` vào iPhone trên Windows

### Cách A: Dùng **Sideloadly** (nhanh nhất, miễn phí, cần Apple ID thường)
1. Tải và cài **Sideloadly** (bản Windows) + đảm bảo đã cài **iTunes** (bản tải trực tiếp từ Apple, không dùng bản Microsoft Store nếu Sideloadly báo thiếu).
2. Cắm iPhone vào máy tính bằng cáp USB, bấm **Tin cậy (Trust)** trên iPhone.
3. Mở Sideloadly, kéo file `MinhThanhTone_unsigned.ipa` vào ô IPA, nhập email Apple ID của bạn.
4. Bấm **Start** và nhập mật khẩu Apple ID khi được hỏi.
5. Sau khi cài xong, trên iPhone vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị**, chọn Apple ID của bạn và bấm **Tin cậy** để mở app.

### Cách B: Dùng chứng chỉ `.p12` / 3uTools / TrollStore
- **Chứng chỉ `.p12` hoặc 3uTools:** Chọn mục ký IPA trong 3uTools (hoặc công cụ ký `.p12` như ESign/Feather/GBox), nạp `MinhThanhTone_unsigned.ipa` để ký và cài bình thường (dùng được lâu dài không cần gia hạn mỗi 7 ngày như Apple ID miễn phí).
- **TrollStore (máy hỗ trợ):** Chuyển `MinhThanhTone_unsigned.ipa` sang iPhone và mở bằng TrollStore để cài vĩnh viễn.

---

## 4. Lưu ý kỹ thuật khi dùng trên YouTube Mobile
- Lần đầu vào YouTube, hãy bấm nút **Play** trên video để iPhone mở khóa luồng âm thanh (`AudioContext`), sau đó kéo thanh tone là có tác dụng ngay.
- Nếu gặp video đặc biệt mà YouTube không cho xử lý tiếng ở giao diện mobile, bấm nút **`•••`** ở góc trên bên phải thanh tìm kiếm → chọn **"Bật chế độ MSE Tương thích"** để chuyển sang luồng YouTube chuẩn Desktop.
