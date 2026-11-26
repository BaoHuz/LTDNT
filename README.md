# Đồ án: Ứng dụng hỗ trợ thu chi cá nhân

Ứ dụng quản lý tài chính cá nhân gồm hai phần:

- **Flutter** (`personal_finance_app/`) — di động (Android/iOS/Web/Windows)
- **ASP.NET Core Web API** (`WebApp/`) — REST API, .NET 10, SQL Server, Dapper, JWT, BCrypt

## Công nghệ

- Flutter / Dart, SQLite (`sqflite`), `flutter_secure_storage`
- ASP.NET Core, .NET 10, Dapper, SQL Server
- JWT Authentication, BCrypt, phân quyền Member/Admin

## Tính năng chính

- **Xác thực & phân quyền**: Đăng ký, đăng nhập, logout, đổi mật khẩu, lưu token bảo mật; phân quyền Member và Admin.
- **Quản lý ví**: CRUD ví (Tiền mặt, Ngân hàng, Ví điện tử), tính số dư tự động theo giao dịch.
- **Danh mục thu/chi**: Phân loại, màu sắc, danh mục hệ thống vs tự tạo, kiểm tra trước khi xóa.
- **Giao dịch**: CRUD, phân trang, tìm kiếm, lọc, đính kèm ảnh hóa đơn, xem chi tiết và giao dịch liên quan.
- **Báo cáo**: Tổng hợp theo tháng, phân bổ chi tiêu theo danh mục, biểu đồ 6 tháng, xuất PDF/Excel.
- **Ngân sách**: Giới hạn chi theo danh mục, cảnh báo mức an toàn / sắp vượt / đã vượt.
- **Admin Dashboard**: Thống kê thành viên, giao dịch, dòng tiền hệ thống.
- **Ngoại tuyến & đồng bộ**: Cache SQLite, badge giao dịch chờ đồng bộ, tự động đẩy lên API khi có mạng.

## Cấu trúc thư mục

```
PersonalFinance/
├── PersonalFinance.sql              # Script SQL Server (chạy lại không xóa dữ liệu)
├── README.md
├── .gitignore
├── WebApp/                          # ASP.NET Core API (.NET 10)
│   ├── Api/Controllers
│   ├── Api/Models
│   ├── Api/Repositories
│   ├── Api/Services
│   ├── appsettings.json
│   └── WebApp.csproj
└── personal_finance_app/            # Flutter app
    ├── lib/
    ├── pubspec.yaml
    ├── android, web, windows
    └── README.md                    # Hướng dẫn chạy Flutter
```

## Bắt đầu

### 1. Tạo database

Mở SQL Server Management Studio, kết nối `localhost\SQLEXPRESS`, mở `PersonalFinance.sql` và Execute. Script có thể chạy lại mà không xóa dữ liệu hiện có.

Cấp quyền Admin cho tài khoản của bạn:

```sql
USE PersonalFinance;
UPDATE dbo.Member SET RoleId = 2 WHERE Email = 'email-cua-ban@example.com';
```

Nếu dùng instance SQL khác, sửa `ConnectionStrings:PersonalFinance` trong `WebApp/appsettings.json`.

### 2. Chạy API

Yêu cầu .NET SDK 10:

```powershell
cd WebApp
dotnet restore
dotnet watch run
```

Kiểm tra: `http://localhost:5221/health` → `"status":"ok"`.

Trước khi triển khai thật, cấu hình `Jwt:SecretKey` bằng biến môi trường hoặc .NET User Secrets (không commit vào Git).

### 3. Chạy Flutter

```powershell
cd personal_finance_app
flutter pub get
flutter analyze
flutter run
```

`API_URL` mặc định dùng `10.0.2.2:5221` (Android emulator). Với Windows/Web, chỉnh `.env` thành `http://localhost:5221`.

### 4. Đăng nhập Google

Tạo OAuth 2.0 Web Client trên Google Cloud Console, rồi cấu hình:

- `personal_finance_app/.env`: `GOOGLE_CLIENT_ID` và `GOOGLE_CLIENT_SECRET`
- `WebApp/appsettings.json`: `"Google": { "ClientId": "..." }`

Thêm Redirect URI `http://localhost:8000` trong Google Cloud Console.

## Kiểm thử nhanh

1. Đăng ký → hệ thống tự tạo ví tiền mặt.
2. Đăng nhập, tạo thêm ví, thêm khoản thu/chi.
3. Tạo ngân sách cho danh mục chi và thêm giao dịch tới ngưỡng 80%.
4. Tắt API, thêm giao dịch → lưu SQLite chờ đồng bộ.
5. Bật lại API → dữ liệu tự đồng bộ.

## Lưu ý môi trường

Máy phát triển dùng .NET SDK 9 nên API được kiểm tra biên dịch bằng override `TargetFramework=net9.0`. `WebApp.csproj` vẫn nhắm `net10.0` đúng yêu cầu môn học; cài .NET SDK 10 để chạy cấu hình cuối.

## Giấy phép

Đồ án môn Công nghệ Lập trình đa nền tảng
