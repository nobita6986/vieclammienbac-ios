# Hướng dẫn Hệ thống Thiết kế (Design System & UX Guidelines) — App Việc làm HRPartner (iOS cho NLĐ)

Bạn là **T1-iOS** phụ trách phát triển ứng dụng **Việc làm dành cho Người Lao Động (NLĐ)** thuộc hệ sinh thái **HRPartner (HRP Việt Nam)** bằng **SwiftUI (iOS 16+)**.
Mục tiêu bắt buộc: App Việc làm cho NLĐ phải **đồng nhất 100% ngôn ngữ thị giác, cảm giác chạm và chuẩn Apple HIG** với app `HRP BI` của hệ sinh thái, đồng thời tối ưu bố cục thoáng, dễ đọc, dễ thao tác cho công nhân / người tìm việc (Worker-first).

---

## 1. Triết lý thị giác & Bối cảnh người dùng (NLĐ)

- **Sạch, ấm, tin cậy & dễ đọc ngoài trời**: Luôn khóa **Light Mode** (`.preferredColorScheme(.light)`) với nền trắng ngà ấm `#F8F7F5` và thẻ trắng `#FFFFFF`, tương phản cao để NLĐ dễ nhìn ngay cả dưới ánh nắng ngoài cổng khu công nghiệp.
- **Native iOS HIG trước tiên**: Dùng SF Symbols, bo góc liên tục (`style: .continuous`), hiệu ứng mờ kính (`.ultraThinMaterial`) ở thanh điều hướng và toast banner, phản hồi rung (`HapticsManager`), không làm UI kiểu WebView hay đổ bóng dày kiểu cũ.
- **Tối ưu cho NLĐ (không bê nguyên mật độ dữ liệu của app quản trị BI)**:
  - Trên mỗi thẻ việc làm, **3 thông tin NLĐ cần nhìn thấy trong 2 giây đầu**: **(1) Mức thu nhập / Lương cơ bản (VND)**, **(2) Tên nhà máy / Khu công nghiệp / Tỉnh**, **(3) Ca làm việc & Hình thức (Thời vụ / Chính thức)**.
  - Ngôn ngữ tiếng Việt gần gũi, ngắn gọn, rõ ràng — **tuyệt đối không hiển thị** mã kỹ thuật (`slug`, `UUID`, `PUBLISHED`, `THOI_VU`...) ra giao diện người dùng.

---

## 2. Hệ thống Màu sắc (Design Tokens chuẩn HRPartner)

Dùng đúng bộ token màu của hệ sinh thái (sRGB Hex):

### Màu thương hiệu (HRP Brand Orange — Mặc định)
- `primary`: `#EA580C` (Cam HRP — CTA chính, tab đang chọn, điểm nhấn mức lương/huy hiệu chính)
- `primaryLight`: `#FFF1E6` (Nền chip lọc đang chọn, nút phụ, badge nổi bật nhẹ)
- `primaryDark`: `#9A3412` (Chữ nhấn đậm trên nền cam nhạt)
- `accent`: `#C2410C` (Trạng thái nhấn/tương tác đậm hơn)
- `background`: `#F8F7F5` (Nền toàn màn hình — trắng ngà ấm, giảm chói)
- `surface`: `#FFFFFF` (Bề mặt thẻ nội dung chính)
- `topBar`: `#FFF8F3` (Phủ ánh cam rất nhẹ trên nền `.ultraThinMaterial` của Top Bar)
- `topBarBorder`: `#F2DFD0` (Viền mỏng cho khung logo và nút tròn trên Top Bar)

### Màu ngữ nghĩa (Semantic Colors)
- **Tích cực / Đang tuyển / Lương thưởng / Xác thực**: Text `#166534` · Bg `#DCFCE7` · Border `#86EFAC`
- **Cảnh báo / Sắp hết hạn / Lưu ý**: Text `#92400E` · Bg `#FEF3C7` · Border `#FDE68A`
- **Lỗi / Hủy / Cảnh báo đỏ**: Text `#991B1B` · Bg `#FEE2E2` · Border `#FCA5A5`
- **Thông tin / Bộ đếm số tin / Nhãn phụ**: Text `#1E40AF` · Bg `#DBEAFE` · Border `#93C5FD`

### Màu chữ & Viền trung tính
- `textPrimary`: `#0F172A` (Tiêu đề, tên công ty, nội dung chính)
- `textSecondary`: `#475569` (Mô tả phụ, địa điểm, metadata)
- `textMuted`: `#64748B` (Placeholder, ghi chú phụ, icon chưa chọn)
- `borderSubtle`: `#E2E8F0` (Viền hairline `0.5pt–0.8pt`)
- `surfaceMuted`: `#F5F4F2` (Nền ô phụ, ô tìm kiếm, chip chưa chọn, khối tóm tắt trong thẻ)

---

## 3. Hình học, Bề mặt & Đổ bóng (Geometry & Surfaces)

**Mọi góc bo đều dùng `RoundedRectangle(cornerRadius: ..., style: .continuous)`** với đúng 4 bậc chuẩn:
- `radiusXS = 8pt`: Chip nhỏ, badge trạng thái, logo nhỏ.
- `radiusMD = 12pt`: Ô nhập liệu (`TextField`), nút bấm chính/phụ, ô thông số phụ bên trong thẻ (`hrpMutedTile`).
- `radiusCard = 16pt`: Thẻ việc làm, thẻ thông tin chi tiết, toast banner (`hrpCardSurface`).
- `radiusHero = 22pt`: Thẻ đăng nhập, thẻ hero nổi bật, bo góc Bottom Sheet (`presentationCornerRadius(22)` trên iOS 16.4+).

**Chuẩn 2 lớp bề mặt (dùng thống nhất toàn app):**
1. **Card chính (`hrpCardSurface`)**: nền `#FFFFFF`, viền `borderSubtle.opacity(0.85)` dày `0.65pt`, bóng nhẹ `Color.black.opacity(0.04)`, `radius: 8, y: 2` (không đổ bóng nặng/đen).
2. **Ô phụ bên trong thẻ (`hrpMutedTile`)**: nền `#F5F4F2`, viền `borderSubtle.opacity(0.7)` dày `0.6pt`, không đổ bóng.

---

## 4. Typography & Hiển thị Số liệu

- Dùng font hệ thống **SF Pro** (SwiftUI Dynamic Type) để tự động hỗ trợ cỡ chữ của iOS.
- Thứ bậc chữ chuẩn:
  - Tên thương hiệu Top Bar: `.system(size: 17, weight: .heavy)`.
  - Tiêu đề màn hình / Tên vị trí việc làm: `.headline` / `.subheadline.weight(.bold)`, tối đa 2 dòng rõ ràng.
  - Con số quan trọng (mức lương VND, phụ cấp, số tin đang tuyển, số lượng cần tuyển): luôn gắn `.monospacedDigit()` (và `.contentTransition(.numericText())` khi số thay đổi động).
  - Chip / Nhãn trạng thái: `.caption2.weight(.bold)` dạng `Capsule()` hoặc bo `8pt`.
- Không dồn chữ: Giữa các nhóm thông tin trong thẻ có khoảng thở tối thiểu `8–12pt`; khoảng cách giữa các thẻ trong danh sách `10–12pt`; padding lề màn hình `14–16pt`.

---

## 5. Kiến trúc Khung App & Component chuẩn (App Shell & Controls)

- **Top App Bar:**
  - Bên trái: Khung logo HRPartner `40×40pt` nền trắng bo `12pt`, viền `topBarBorder`, đổ bóng rất nhẹ + tên app đầy đủ **`Việc làm HRPartner`** + phụ đề ngắn khi đăng nhập (`NLĐ · <Tên>`, `Vendor · <Tên>`, `CTV · <Tên>`).
  - Bên phải: Nút icon tròn `36×36pt` nền trắng `opacity(0.92)`, viền `topBarBorder` `0.8pt` (menu tài khoản). Không đặt nút đổi skin trên header.
  - Đường kẻ chân Top Bar là hairline `0.5pt` màu `borderSubtle.opacity(0.85)`.
- **Bottom Navigation Bar:**
  - Chiều cao vùng chạm `>= 49pt`, có đường hairline `0.5pt` phía trên.
  - Tối đa 3–5 tab theo đúng phân quyền 4 vai trò (`PortalRouteGuard`).
  - Icon SF Symbols đổi trạng thái rõ ràng: `.fill` màu `primary` khi đang chọn vs outline màu `textMuted` khi chưa chọn; animate pill từ `primaryLight.opacity(0)` sang `primaryLight` (không dùng `Color.clear` để tránh nháy đen).
- **Bottom Sheet (`hrpSheetPresentation`):**
  - Mọi màn chi tiết việc làm, bộ lọc nâng cao, form ứng tuyển nhanh đều mở bằng sheet có `.presentationDetents([.medium, .large])`, `.presentationDragIndicator(.visible)`, bo góc `22pt`.
  - Trong màn chi tiết việc làm: chia rõ các khối trực quan và thanh CTA ghim ở đáy (sticky bottom bar) nằm trọn trong vùng an toàn safe area.
- **Phản hồi tương tác & Haptics:**
  - Dùng `HrpPressableButtonStyle` (thu nhẹ `0.97` với spring `response: 0.28, dampingFraction: 0.78`, tự tôn trọng `@Environment(\.accessibilityReduceMotion)`).
  - Dùng `HapticsManager`: `.selection()` khi chuyển tab/chọn chip lọc, `.lightImpact()` khi mở sheet/tải thêm, `.success()` khi ứng tuyển/chấm công thành công, `.warning()` / `.error()` khi xác nhận hủy hoặc báo lỗi.
- **Toast Banner nổi ở cạnh trên:** nền `.ultraThinMaterial` pha `successBg`/`dangerBg` (`opacity 0.88`), bo `16pt`, viền semantic `0.8pt`, bóng nhẹ `radius: 12`, hỗ trợ vuốt lên để đóng hoặc nút `×` vùng chạm `44×44pt`.
- **Tải thêm (Pagination):** dùng nút `HrpLoadMoreButton` (`minHeight: 44pt`, viền `primary.opacity(0.38)`, nền trắng, hiển thị rõ số đang hiện / tổng số nếu có).
- **Đóng bàn phím tự nhiên:** gắn `.scrollDismissesKeyboard(.interactively)` và tap ra ngoài không chặn nút bấm (`dismissKeyboardOnTapOutside()`).

---

## 6. Trạng thái màn hình & Quy tắc Chất lượng (Bắt buộc)

- Đủ 4 trạng thái cho mọi danh sách: Loading, Empty State, Error State, và Data State.
- Vùng chạm tối thiểu `44×44pt` cho mọi nút icon, nút đóng, chip lọc và dòng danh sách.
- Chống bấm đúp (Duplicate-submit guard) cho mọi thao tác gửi form kèm `ProgressView()` ngay trong nút CTA.
- Không lạm dụng màu sắc / gradient sặc sỡ: Giữ tối đa 1 màu thương hiệu trên mỗi màn hình; dùng màu semantic chỉ cho trạng thái có ý nghĩa thực sự.

---

## 7. Đầu ra cần có khi thiết kế & code màn hình mới

- Xây dựng / tái sử dụng đúng `Theme.swift` (`SemanticColors`, `HrpPalette`, `HrpDesignTokens`, `HapticsManager`, `HrpPressableButtonStyle`, `hrpCardSurface`, `hrpMutedTile`, `hrpSheetPresentation`, `HrpLoadMoreButton`, `dismissKeyboardOnTapOutside`).
- Gắn `accessibilityIdentifier` rõ ràng cho các thành phần tương tác chính để thuận tiện viết XCTest / UI Test.
