using System.Net.Http.Headers;
using System.Text.Json;

namespace WebApp.Api.Services;

public sealed record GoogleIdentityVerification(
    bool IsValid,
    string? Email,
    string? Name,
    string? Error,
    int StatusCode);

public sealed class GoogleIdentityService(IConfiguration configuration)
{
    private static readonly HttpClient Http = new();

    public async Task<GoogleIdentityVerification> VerifyAsync(string? idToken, string? accessToken = null)
    {
        if (!string.IsNullOrWhiteSpace(idToken))
        {
            var idTokenResult = await VerifyIdTokenAsync(idToken.Trim());
            if (idTokenResult.IsValid || string.IsNullOrWhiteSpace(accessToken))
            {
                return idTokenResult;
            }
        }

        if (!string.IsNullOrWhiteSpace(accessToken))
        {
            return await VerifyAccessTokenAsync(accessToken.Trim());
        }

        return Invalid("Thiếu thông tin xác thực từ Google (idToken / accessToken).", StatusCodes.Status400BadRequest);
    }

    private async Task<GoogleIdentityVerification> VerifyIdTokenAsync(string idToken)
    {
        try
        {
            using var response = await Http.GetAsync(
                $"https://oauth2.googleapis.com/tokeninfo?id_token={Uri.EscapeDataString(idToken)}");
            if (!response.IsSuccessStatusCode)
                return Invalid("ID Token Google không hợp lệ hoặc đã hết hạn.", StatusCodes.Status401Unauthorized);

            using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var root = document.RootElement;

            var issuer = root.TryGetProperty("iss", out var iss) ? iss.GetString() : null;
            var audience = root.TryGetProperty("aud", out var aud) ? aud.GetString() : null;
            var email = root.TryGetProperty("email", out var emailElement)
                ? emailElement.GetString()
                : null;
            var name = root.TryGetProperty("name", out var nameElement)
                ? nameElement.GetString()
                : null;
            var emailVerified = root.TryGetProperty("email_verified", out var verified)
                && (verified.ValueKind == JsonValueKind.True ||
                    string.Equals(verified.GetString(), "true", StringComparison.OrdinalIgnoreCase));
            long expSeconds = 0;
            var expires = root.TryGetProperty("exp", out var exp)
                && long.TryParse(
                    exp.ValueKind == JsonValueKind.String ? exp.GetString() : exp.GetRawText(),
                    out expSeconds);

            var configuredClientId = configuration["Google:ClientId"]?.Trim();
            if (!string.IsNullOrWhiteSpace(configuredClientId) &&
                !string.IsNullOrWhiteSpace(audience) &&
                !string.Equals(audience, configuredClientId, StringComparison.Ordinal))
            {
                return Invalid("Google Client ID trong Flutter và API không khớp.", StatusCodes.Status401Unauthorized);
            }
            if (issuer is not ("accounts.google.com" or "https://accounts.google.com"))
                return Invalid("Google trả về nhà phát hành token không hợp lệ.", StatusCodes.Status401Unauthorized);
            if (!emailVerified)
                return Invalid("Email Google chưa được xác minh.", StatusCodes.Status401Unauthorized);
            if (!expires)
                return Invalid("Không xác định được thời hạn của ID Token Google.", StatusCodes.Status401Unauthorized);
            if (DateTimeOffset.UtcNow.ToUnixTimeSeconds() >= expSeconds)
                return Invalid("ID Token Google đã hết hạn.", StatusCodes.Status401Unauthorized);
            if (string.IsNullOrWhiteSpace(email))
                return Invalid("Google không trả về email tài khoản.", StatusCodes.Status401Unauthorized);

            return new GoogleIdentityVerification(
                true,
                email.Trim().ToLowerInvariant(),
                string.IsNullOrWhiteSpace(name) ? email : name,
                null,
                StatusCodes.Status200OK);
        }
        catch (HttpRequestException)
        {
            return Invalid("Không thể kết nối Google để xác minh đăng nhập.", StatusCodes.Status503ServiceUnavailable);
        }
        catch (JsonException)
        {
            return Invalid("Google trả về dữ liệu xác minh không hợp lệ.", StatusCodes.Status502BadGateway);
        }
    }

    private static async Task<GoogleIdentityVerification> VerifyAccessTokenAsync(string accessToken)
    {
        try
        {
            using var request = new HttpRequestMessage(
                HttpMethod.Get,
                "https://www.googleapis.com/oauth2/v3/userinfo");
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);

            using var response = await Http.SendAsync(request);
            if (!response.IsSuccessStatusCode)
            {
                return Invalid("Access Token Google không hợp lệ hoặc đã hết hạn.", StatusCodes.Status401Unauthorized);
            }

            using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
            var root = document.RootElement;

            var email = root.TryGetProperty("email", out var emailElement)
                ? emailElement.GetString()
                : null;
            var name = root.TryGetProperty("name", out var nameElement)
                ? nameElement.GetString()
                : null;
            var emailVerified = !root.TryGetProperty("email_verified", out var verified)
                || verified.ValueKind == JsonValueKind.True
                || string.Equals(verified.GetString(), "true", StringComparison.OrdinalIgnoreCase);

            if (string.IsNullOrWhiteSpace(email))
            {
                return Invalid("Google không trả về email tài khoản.", StatusCodes.Status401Unauthorized);
            }
            if (!emailVerified)
            {
                return Invalid("Email Google chưa được xác minh.", StatusCodes.Status401Unauthorized);
            }

            return new GoogleIdentityVerification(
                true,
                email.Trim().ToLowerInvariant(),
                string.IsNullOrWhiteSpace(name) ? email : name,
                null,
                StatusCodes.Status200OK);
        }
        catch (HttpRequestException)
        {
            return Invalid("Không thể kết nối Google để xác minh Access Token.", StatusCodes.Status503ServiceUnavailable);
        }
        catch (JsonException)
        {
            return Invalid("Google trả về dữ liệu người dùng không hợp lệ.", StatusCodes.Status502BadGateway);
        }
    }

    private static GoogleIdentityVerification Invalid(string error, int statusCode) =>
        new(false, null, null, error, statusCode);
}
