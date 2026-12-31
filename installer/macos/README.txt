CB File Hub for macOS
=====================

ENGLISH

1. Drag "CB File Hub" onto the "Applications" folder.
2. Open "CB File Hub" from Applications. macOS says it cannot verify the
   app: click "Done" (do NOT click "Move to Trash").
3. Open System Settings > Privacy & Security, scroll down to the Security
   section and click "Open Anyway" next to the "CB File Hub" message.
   (The button only stays there for about an hour after step 2.)
4. Confirm with "Open Anyway" and your password. From then on the app opens
   normally.

5. When the app suggests Full Disk Access, click "Open System Settings" and
   follow the guide beside it. "Not now" is fine too: come back later from
   Settings > System > Permissions.
   - macOS 27.3 or later: click "Full Disk Access", click "+" and choose
     CB File Hub in Applications. Click "Bypass System Protections" (not
     "Choose Folders"), confirm each warning, click "Turn On Full Disk
     Access" and enter your password. Then click "Quit Now" and open the app
     again.
   - Earlier macOS: drag the CB File Hub icon into the list, approve with
     Touch ID or your password, then choose "Quit & Reopen".
   If CB File Hub is already listed, just switch it on. If it is already on
   and the app still asks, remove it with the "-" button and add it again.

Why: the app is not notarized with a paid Apple Developer ID, so macOS asks
you to allow it once.

If macOS says the app "is damaged", run this in Terminal and open it again:
    xattr -dr com.apple.quarantine "/Applications/CB File Hub.app"


TIẾNG VIỆT

1. Kéo "CB File Hub" vào thư mục "Applications".
2. Mở "CB File Hub" từ Applications. macOS báo không xác minh được ứng dụng:
   bấm "Done" / "Xong" (KHÔNG bấm "Move to Trash").
3. Mở System Settings (Cài đặt hệ thống) > Privacy & Security (Quyền riêng tư
   & Bảo mật), kéo xuống mục Security (Bảo mật) và bấm "Open Anyway" (Vẫn mở)
   cạnh dòng thông báo về "CB File Hub".
   (Nút này chỉ hiện trong khoảng một giờ sau bước 2.)
4. Xác nhận "Open Anyway" và nhập mật khẩu. Từ lần sau ứng dụng mở bình
   thường.

5. Khi ứng dụng gợi ý bật Full Disk Access (Quyền truy cập đầy đủ vào ổ đĩa),
   bấm "Mở Cài đặt hệ thống" rồi làm theo bảng hướng dẫn bên cạnh. Bạn cũng có
   thể chọn "Để sau" và quay lại từ Cài đặt > Hệ thống > Quyền truy cập.
   - macOS 27.3 trở lên: bấm "Full Disk Access", bấm "+" rồi chọn CB File Hub
     trong Applications (Ứng dụng). Bấm "Bypass System Protections" (Bỏ qua
     các biện pháp bảo vệ hệ thống), không bấm "Choose Folders" (Chọn các thư
     mục), xác nhận từng cảnh báo, bấm "Turn On Full Disk Access" (Bật Quyền
     truy cập đầy đủ vào ổ đĩa) và nhập mật khẩu. Sau đó bấm "Quit Now" (Thoát
     ngay bây giờ) và mở lại ứng dụng.
   - macOS cũ hơn: kéo biểu tượng CB File Hub vào danh sách, xác nhận bằng
     Touch ID hoặc mật khẩu, rồi chọn "Quit & Reopen" (Thoát & Mở lại).
   Nếu CB File Hub đã có trong danh sách thì chỉ cần bật công tắc. Nếu công tắc
   đã bật mà ứng dụng vẫn xin quyền, xoá nó bằng nút "-" rồi thêm lại.

Lý do: ứng dụng chưa được notarize bằng Apple Developer ID trả phí, nên macOS
yêu cầu bạn cho phép một lần.

Nếu macOS báo ứng dụng "bị hỏng" (damaged), chạy lệnh sau trong Terminal rồi
mở lại:
    xattr -dr com.apple.quarantine "/Applications/CB File Hub.app"
