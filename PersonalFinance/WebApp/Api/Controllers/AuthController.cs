using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using WebApp.Api.Models;
using WebApp.Api.Repositories;
using WebApp.Api.Services;

namespace WebApp.Api.Controllers;

[Route("api/auth")]
public sealed class AuthController(
    AuthRepository repository,
    TokenService tokens,
    GoogleIdentityService googleIdentity) : ApiControllerBase
{
    [AllowAnonymous, HttpPost("register")]
    public async Task<ActionResult<LoginResponse>> Register(RegisterRequest request)
    {
        if (await repository.EmailExistsAsync(request.Email)) return Conflict(new LoginResponse(false, "Email đã tồn tại.", null, null, null, null));
        var member = await repository.RegisterAsync(request);
        return Ok(new LoginResponse(true, "Đăng ký thành công.", tokens.Create(member), member.Email, member.DisplayName, member.Role));
    }

    [AllowAnonymous, HttpPost("login")]
    public async Task<ActionResult<LoginResponse>> Login(LoginRequest request)
    {
        var member = await repository.FindByEmailAsync(request.Email);
        if (member is null || !member.IsActive || !BCrypt.Net.BCrypt.Verify(request.Password, member.PasswordHash))
            return Unauthorized(new LoginResponse(false, "Email hoặc mật khẩu không đúng.", null, null, null, null));
        return Ok(new LoginResponse(true, "Đăng nhập thành công.", tokens.Create(member), member.Email, member.DisplayName, member.Role));
    }

    [Authorize, HttpPost("change-password")]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest request) =>
        await repository.ChangePasswordAsync(MemberId, request.CurrentPassword, request.NewPassword)
            ? Ok(new { message = "Đổi mật khẩu thành công." })
            : BadRequest(new { message = "Mật khẩu hiện tại không đúng." });

    [Authorize, HttpGet("profile")]
    public async Task<IActionResult> GetProfile()
    {
        var member = await repository.FindByIdAsync(MemberId);
        if (member is null) return NotFound(new { message = "Không tìm thấy hồ sơ." });
        return Ok(new
        {
            member.MemberId,
            member.Email,
            member.DisplayName,
            Role = (int)member.Role,
            member.CreatedAt
        });
    }

    [Authorize, HttpPut("profile")]
    public async Task<IActionResult> UpdateProfile(UpdateProfileRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.DisplayName))
            return BadRequest(new { message = "Họ tên không được để trống." });
        return await repository.UpdateProfileAsync(MemberId, request.DisplayName)
            ? Ok(new { message = "Cập nhật hồ sơ thành công.", displayName = request.DisplayName.Trim() })
            : NotFound(new { message = "Không tìm thấy tài khoản." });
    }

    [AllowAnonymous, HttpPost("google")]
    public async Task<ActionResult<LoginResponse>> GoogleLogin(GoogleLoginRequest request)
    {
        var identity = await googleIdentity.VerifyAsync(request.IdToken, request.AccessToken);
        if (!identity.IsValid)
            return StatusCode(
                identity.StatusCode,
                new LoginResponse(false, identity.Error!, null, null, null, null));

        var member = await repository.FindOrCreateGoogleAsync(identity.Email!, identity.Name!);
        if (!member.IsActive)
            return Unauthorized(new LoginResponse(false, "Tài khoản đã bị khóa.", null, null, null, null));
        return Ok(new LoginResponse(true, "Đăng nhập Google thành công.", tokens.Create(member), member.Email, member.DisplayName, member.Role));
    }

    [AllowAnonymous, HttpPost("forgot-password")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest request)
    {
        var otp = await repository.GeneratePasswordResetOtpAsync(request.Email);
        if (otp is null)
            return NotFound(new { message = "Không tìm thấy tài khoản với email này." });
        return Ok(new
        {
            message = $"Mã OTP khôi phục mật khẩu đã được gửi tới {request.Email}. (Mã OTP hiệu lực 10 phút)",
            otpDemo = otp
        });
    }

    [AllowAnonymous, HttpPost("reset-password")]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest request) =>
        await repository.ResetPasswordWithOtpAsync(request.Email, request.Otp, request.NewPassword)
            ? Ok(new { message = "Đặt lại mật khẩu thành công. Vui lòng đăng nhập bằng mật khẩu mới." })
            : BadRequest(new { message = "Mã OTP không đúng hoặc đã hết hạn." });
}
