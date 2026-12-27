# WiseEdu GPLX

App Android ôn thi lý thuyết giấy phép lái xe Việt Nam, viết bằng Flutter. App chạy không cần mạng; mạng chỉ dùng cho quảng cáo và mua gói Pro.

## Chức năng

- Học tự động: mỗi ngày app xếp sẵn câu cần ôn và câu mới theo ngày thi, tự chuyển câu, câu sai tự quay lại.
- Nghe đủ mọi câu của hạng đang chọn, gồm lời tả hình của 318 câu có hình, bằng giọng đọc tiếng Việt có trên máy. Vẫn đọc khi tắt màn hình, có nút điều khiển ở màn hình khóa, và nhớ câu đang nghe dở.
- Âm nền khi ôn, học tự động và nghe câu hỏi: tiếng ồn hồng hoặc nhịp 6 Hz, mặc định tắt. App so tỉ lệ nhớ từ hôm sau giữa các âm nền. Không quảng cáo là tăng trí nhớ, vì [các nghiên cứu cho kết quả trái ngược](https://pmc.ncbi.nlm.nih.gov/articles/PMC10329717/).
- Ôn câu hỏi theo sáu chương, chấm ngay sau khi chọn.
- Thi thử tính giờ theo đúng số câu, thời gian và điểm đạt của từng hạng A1, A, B1, B, C1, C, D.
- Ôn riêng câu điểm liệt, câu hay sai và câu đã lưu.
- Lái xe mô phỏng 3D: thi sa hình hạng B có chấm điểm, luyện từng bài, lái tự do trong phố.
- Xe tải đường dài: lái đầu kéo kèm rơ moóc từ trong cabin, nhận chuyến hàng, đỗ vào kho, lấy tiền công trong game.
- Xem đường thật bằng Google Street View (cần khóa Google Maps, xem mục Lái xe mô phỏng).
- Tra cứu biển báo, con số và quy tắc cần nhớ.
- Lưu tiến độ và lịch sử thi trên máy.
- Quảng cáo AdMob và gói Pro mua một lần: tắt quảng cáo, dùng phần học tự động sau 7 ngày thử. Khi `pro_lifetime` chưa được bán trên Play Console, phần học tự động không bị khóa.

## Cấu trúc đề đổi từ 1/3/2027

Thông tư 108/2026/TT-BCA tăng số câu và bỏ câu điểm liệt. App chọn cấu trúc theo ngày thi người học nhập, hoặc theo ngày hiện tại.

| Hạng | Đến hết 28/2/2027 (câu / phút / đạt) | Từ 1/3/2027 |
|---|---|---|
| A1 | 25 / 19 / 21 | 40 / 27 / 36 |
| A | 25 / 19 / 23 | 40 / 27 / 36 |
| B1 | 25 / 19 / 23 | 50 / 33 / 45 |
| B | 30 / 20 / 27 | 50 / 33 / 45 |
| C1 | 35 / 22 / 32 | 60 / 40 / 54 |
| C | 40 / 24 / 36 | 70 / 47 / 63 |
| D1, D2, D | 45 / 26 / 41 | 80 / 53 / 72 |

Cách chia chương trước 1/3/2027 lấy từ Công văn 2262/CSGT-P5. Cách chia sau ngày đó là **ước lượng theo tỉ lệ cũ**, cần sửa trong `lib/exam/exam_rules.dart` khi có hướng dẫn chính thức. Số liệu mới lấy từ báo chí, chưa đối chiếu với toàn văn thông tư.

## Dữ liệu câu hỏi

`assets/questions/bank.json` chứa đủ 600 câu, lấy từ [PDF của Cục Cảnh sát giao thông](https://cdn.thuvienphapluat.vn/uploads/Hoidapphapluat/2026/NVT/thang06/ngay15/600-cau-hoi-sat-hach.pdf). Đáp án là phương án được gạch chân trong PDF. Nhập lại bằng:

```sh
pip install pymupdf pillow
python3 tools/import_bank.py 600-cau-hoi-sat-hach.pdf
```

Nhóm 250 câu xe máy, 300 câu B1 và các câu điểm liệt lấy từ phụ lục Công văn 2262/CSGT-P5. Bộ câu hỏi cho đề từ 1/3/2027 chưa có ở đây; khi Cục công bố, cần nhập bộ mới trước ngày áp dụng.

`assets/questions/image_descriptions.json` chứa lời tả hình cho chế độ nghe, viết tay theo số câu và không bị lệnh nhập ở trên ghi đè. Lời tả chỉ nêu những gì nhìn thấy, không nêu tên biển hay đáp án. Khi nhập bộ câu hỏi mới, phải viết lại lời tả; `flutter test` báo lỗi nếu câu có hình nào thiếu.

Hình biển báo được vẽ lại bằng `tools/build_signs.py`, âm nền được tạo bằng `tools/build_ambient.py`.

## Lái xe mô phỏng

Mã nằm trong `lib/game/`. Luật chơi, cách xe chạy và chấm điểm viết bằng Dart, chạy không cần mạng. Có hai cách dựng hình:

- **Chân thật** (mặc định trên Android): `ui/real_view.dart` mở WebView chạy trang WebGL trong `assets/real/`. App gửi sân bãi một lần (`world_recorder.dart`), rồi gửi trạng thái xe ở mỗi khung hình (`live_state.dart`). Trang tự hạ chất lượng khi máy chậm; vẫn quá chậm thì app chuyển sang bản nhẹ.
- **Nhẹ**: vẽ trên Canvas (`scene.dart` và các tệp `*_view.dart`), dùng cho máy yếu và bản web.

Mã nguồn trang WebGL nằm ở `tool/real_view/`. Sửa xong thì đóng gói lại: `cd tool/real_view && npm install && npm run build`.

Các tệp chính:

- `course.dart`, `course_session.dart`: sân 11 bài và phần chấm điểm. Mức trừ theo Thông tư 12/2025/TT-BCA, kích thước hình theo QCVN 15:2026/BCA. Xe số tự động được miễn bài thay đổi số. Từ 1/3/2027 áp dụng Thông tư 108/2026/TT-BCA; cần đối chiếu lại với toàn văn phụ lục trước ngày đó.
- `city_session.dart`: lái tự do, có đèn tín hiệu, xe cộ, người đi bộ. Mức trừ điểm ở chế độ này do app tự đặt.
- `haul_session.dart`, `highway.dart`, `truck.dart`: xe tải đường dài. Quốc lộ, khoảng cách và tiền công do app tự đặt; tên kho chỉ để dễ nhớ.
- `cabin_view.dart`, `mirrors.dart`: chỗ đặt các bộ phận khoang lái, khoang lái của đồ họa nhẹ, góc gương người lái đã chỉnh. Khoang của đồ họa chân thật ở `tool/real_view/src/vehicles.js`; máy dọc dùng khoang thu hẹp bề ngang để thấy đủ gương.
- Đồ họa chân thật chạy chậm thì app thử cách ghép WebView còn lại, vẫn chậm mới về đồ họa nhẹ. Số đo lần gần nhất hiện ở công tắc "Đồ họa chân thật" và trong hộp Tạm dừng.
- `test/game_driver.dart`: người lái máy, chạy trọn 11 bài để kiểm tra sân đi được và chấm đúng.

Mục **Xem đường thật** mở `StreetViewActivity` của Android. Để bật:

1. Tạo dự án trên [Google Cloud](https://console.cloud.google.com/google/maps-apis), gắn tài khoản thanh toán và bật **Maps SDK for Android**.
2. Tạo khóa API, giới hạn theo ứng dụng Android với mã `vn.wiseedu.gplx_tuhoc` và SHA-1 của khóa ký.
3. Đặt hạn mức và cảnh báo ngân sách. Google miễn phí 5.000 lượt mở Street View mỗi tháng, sau đó 14 USD cho 1.000 lượt (giá tra ngày 24/12/2026).
4. Build kèm khóa: `ORG_GRADLE_PROJECT_MAPS_API_KEY=<khóa> flutter build apk --release`.

Người học giữ Ga và Phanh, xoay vô lăng để rẽ. Giữa hai ảnh, khung nhìn phóng dần rồi mới chuyển ảnh; đây vẫn là chuỗi ảnh chụp, không phải video. Phần tính toán nằm trong `StreetDriver.kt`, kiểm tra bằng `./gradlew :app:testDebugUnitTest` trong thư mục `android/` (chạy sau lần `flutter build` đầu tiên). Mỗi lần mở màn hình chỉ tạo một khung Street View vì Google tính phí theo khung.

Không có khóa thì app vẫn build được và mục này bị khóa. Điều khoản Google cấm lưu ảnh Street View và cấm đặt ảnh cạnh bản đồ không phải của Google.

## Chạy và build

Cần Flutter 3.50.4 trở lên và JDK 21. Với JDK 17, bước lint của bản release bị lỗi.

```sh
flutter pub get
flutter test
flutter run
flutter build apk --release
```

Bản nhỏ (khoảng 16 MB) để gửi thẳng cho điện thoại 64-bit: `ORG_GRADLE_PROJECT_SIDELOAD=1 flutter build apk --release --target-platform android-arm64 --split-per-abi`.

GitHub Actions build APK nhỏ này cho mỗi lần push; tải file ở mục Artifacts của lần chạy.

## Trước khi phát hành

1. Chốt `applicationId` trong `android/app/build.gradle.kts`. Không đổi được sau khi đã đăng lên Google Play.
2. Tạo khóa ký và `android/key.properties` gồm `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. File này đã bị git bỏ qua.
3. Tạo sản phẩm mua một lần `pro_lifetime` trên Play Console.
4. Build với mã AdMob thật. Nếu bỏ qua, app dùng quảng cáo thử và không có doanh thu.

```sh
ORG_GRADLE_PROJECT_ADMOB_APP_ID=<mã ứng dụng> flutter build appbundle --release \
  --dart-define=ADMOB_BANNER_ID=<mã banner> \
  --dart-define=ADMOB_INTERSTITIAL_ID=<mã toàn màn hình>
```

5. Viết chính sách quyền riêng tư và khai báo Data safety cho AdMob.
6. Trên Play Console, khai báo dịch vụ chạy nền loại phát phương tiện (media playback) cho chế độ nghe khi tắt màn hình.
