using System.Diagnostics;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.FileProviders;
using Microsoft.IdentityModel.Tokens;
using WebApp.Api.Repositories;
using WebApp.Api.Services;

var builder = WebApplication.CreateBuilder(args);
if (!args.Any(a => a.StartsWith("--urls", StringComparison.OrdinalIgnoreCase)))
{
    builder.WebHost.UseUrls("http://0.0.0.0:5221");
}
builder.Services.AddControllers();
builder.Services.AddMemoryCache();
builder.Services.AddHttpClient();
builder.Services.AddCors(options => options.AddPolicy("FlutterClient", policy =>
    policy.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod()));
builder.Services.AddSingleton<SqlConnectionFactory>();
builder.Services.AddScoped<AuthRepository>();
builder.Services.AddScoped<FinanceRepository>();
builder.Services.AddScoped<AdminRepository>();
builder.Services.AddScoped<TokenService>();
builder.Services.AddScoped<FileStorageService>();
builder.Services.AddSingleton<GoogleIdentityService>();

var jwtKey = builder.Configuration["Jwt:SecretKey"]
    ?? throw new InvalidOperationException("Missing Jwt:SecretKey. Configure it with an environment variable or user secrets.");
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer(options =>
{
    options.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateIssuerSigningKey = true,
        ValidateLifetime = true,
        ValidIssuer = builder.Configuration["Jwt:Issuer"],
        ValidAudience = builder.Configuration["Jwt:Audience"],
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
        ClockSkew = TimeSpan.FromMinutes(1)
    };
});
builder.Services.AddAuthorization();

var app = builder.Build();

var uploadsRootPath = FileStorageService.InitializeAndMigrateUploads(app.Environment, app.Configuration);

app.UseExceptionHandler(errorApp =>
{
    errorApp.Run(async context =>
    {
        var feature = context.Features.Get<IExceptionHandlerFeature>();
        var exception = feature?.Error;

        var (statusCode, message) = exception switch
        {
            UnauthorizedAccessException ex => (StatusCodes.Status401Unauthorized, ex.Message),
            ArgumentException ex => (StatusCodes.Status400BadRequest, ex.Message),
            SqlException { Number: 50001 or 50002 } sqlEx => (StatusCodes.Status400BadRequest, sqlEx.Message),
            SqlException => (StatusCodes.Status503ServiceUnavailable, "Không thể kết nối hoặc truy vấn cơ sở dữ liệu SQL Server. Vui lòng kiểm tra trạng thái dịch vụ SQL Server."),
            _ => (StatusCodes.Status500InternalServerError, "Đã xảy ra lỗi hệ thống trong quá trình xử lý yêu cầu.")
        };

        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/json; charset=utf-8";
        await context.Response.WriteAsJsonAsync(new { message });
    });
});

app.UseCors("FlutterClient");
app.UseStaticFiles(new StaticFileOptions
{
    FileProvider = new PhysicalFileProvider(uploadsRootPath),
    RequestPath = "/uploads"
});
app.UseStaticFiles();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.MapGet("/health", () => Results.Ok(new { status = "ok", service = "PersonalFinance API" }));



_ = Task.Run(async () =>
{
    var adbCandidates = new[]
    {
        @"D:\N4HK1\CNLTDNTCUDDD\B1\CDMT\Android\Sdk\platform-tools\adb.exe",
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Android\Sdk\platform-tools\adb.exe"),
        "adb"
    };
    var adbPath = adbCandidates.FirstOrDefault(File.Exists) ?? "adb";

    while (!app.Lifetime.ApplicationStopping.IsCancellationRequested)
    {
        try
        {
            using var proc = Process.Start(new ProcessStartInfo
            {
                FileName = adbPath,
                Arguments = "reverse tcp:5221 tcp:5221",
                CreateNoWindow = true,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true
            });
            if (proc is not null)
            {
                await proc.WaitForExitAsync(app.Lifetime.ApplicationStopping);
            }
        }
        catch
        {

        }

        try
        {
            await Task.Delay(TimeSpan.FromSeconds(8), app.Lifetime.ApplicationStopping);
        }
        catch (OperationCanceledException)
        {
            break;
        }
    }
});

app.Run();

public partial class Program;
