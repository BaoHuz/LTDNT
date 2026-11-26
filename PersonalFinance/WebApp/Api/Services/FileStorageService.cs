namespace WebApp.Api.Services;

public sealed class FileStorageService
{
    public const long MaxFileSizeBytes = 5 * 1024 * 1024;
    private static readonly HashSet<string> AllowedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".jpg", ".jpeg", ".png", ".webp"
    };

    private readonly string _uploadsRootPath;
    private readonly string _legacyUploadsRootPath;

    public FileStorageService(IWebHostEnvironment environment, IConfiguration configuration)
    {
        _uploadsRootPath = ResolveUploadsRootPath(environment, configuration);
        var webRoot = string.IsNullOrWhiteSpace(environment.WebRootPath)
            ? Path.Combine(environment.ContentRootPath, "wwwroot")
            : environment.WebRootPath;
        _legacyUploadsRootPath = Path.GetFullPath(Path.Combine(webRoot, "uploads"));
    }

    public static string ResolveUploadsRootPath(IWebHostEnvironment environment, IConfiguration configuration)
    {
        var configured = configuration["FileStorage:UploadsPath"];
        if (!string.IsNullOrWhiteSpace(configured))
        {
            return Path.GetFullPath(
                Path.IsPathRooted(configured)
                    ? configured
                    : Path.Combine(environment.ContentRootPath, configured));
        }



        return Path.GetFullPath(Path.Combine(environment.ContentRootPath, "..", "AppUploads"));
    }

    public static string InitializeAndMigrateUploads(IWebHostEnvironment environment, IConfiguration configuration)
    {
        var uploadsRoot = ResolveUploadsRootPath(environment, configuration);
        Directory.CreateDirectory(Path.Combine(uploadsRoot, "receipts"));
        Directory.CreateDirectory(Path.Combine(uploadsRoot, "categories"));

        var webRoot = string.IsNullOrWhiteSpace(environment.WebRootPath)
            ? Path.Combine(environment.ContentRootPath, "wwwroot")
            : environment.WebRootPath;
        var legacyUploads = Path.GetFullPath(Path.Combine(webRoot, "uploads"));

        if (Directory.Exists(legacyUploads) &&
            !string.Equals(uploadsRoot, legacyUploads, StringComparison.OrdinalIgnoreCase))
        {
            foreach (var subFolder in new[] { "receipts", "categories" })
            {
                var sourceDir = Path.Combine(legacyUploads, subFolder);
                if (!Directory.Exists(sourceDir)) continue;

                var targetDir = Path.Combine(uploadsRoot, subFolder);
                Directory.CreateDirectory(targetDir);

                foreach (var sourceFile in Directory.GetFiles(sourceDir))
                {
                    var fileName = Path.GetFileName(sourceFile);
                    var destFile = Path.Combine(targetDir, fileName);
                    try
                    {
                        if (!File.Exists(destFile))
                        {
                            File.Copy(sourceFile, destFile, overwrite: false);
                        }
                        File.Delete(sourceFile);
                    }
                    catch
                    {

                    }
                }
            }
        }

        return uploadsRoot;
    }

    public async Task<string> SaveReceiptAsync(IFormFile? file, CancellationToken cancellationToken) =>
        await SaveImageAsync(file, "receipts", cancellationToken);

    public async Task<string> SaveCategoryImageAsync(IFormFile? file, CancellationToken cancellationToken) =>
        await SaveImageAsync(file, "categories", cancellationToken);

    private async Task<string> SaveImageAsync(IFormFile? file, string subFolder, CancellationToken cancellationToken)
    {
        if (file is null || file.Length <= 0)
        {
            throw new ArgumentException("Vui lòng chọn file ảnh hợp lệ (kích thước phải lớn hơn 0 byte).");
        }

        if (file.Length > MaxFileSizeBytes)
        {
            throw new ArgumentException("Kích thước file ảnh vượt quá giới hạn tối đa 5 MB.");
        }

        var originalName = file.FileName ?? string.Empty;
        var extension = Path.GetExtension(originalName).ToLowerInvariant();
        if (string.IsNullOrWhiteSpace(extension) || !AllowedExtensions.Contains(extension))
        {
            throw new ArgumentException("Định dạng file không hợp lệ. Chỉ chấp nhận ảnh JPG, JPEG, PNG hoặc WEBP.");
        }

        await using var inputStream = file.OpenReadStream();
        if (!await IsValidImageSignatureAsync(inputStream, extension, cancellationToken))
        {
            throw new ArgumentException("Nội dung file không phải là định dạng ảnh hợp lệ hoặc file đã bị hỏng.");
        }

        var folder = Path.Combine(_uploadsRootPath, subFolder);
        Directory.CreateDirectory(folder);

        var fileName = $"{Guid.NewGuid():N}{extension}";
        var fullPath = Path.Combine(folder, fileName);

        try
        {
            if (inputStream.CanSeek)
            {
                inputStream.Position = 0;
                await using var outputStream = new FileStream(
                    fullPath,
                    FileMode.CreateNew,
                    FileAccess.Write,
                    FileShare.None,
                    bufferSize: 81920,
                    useAsync: true);
                await inputStream.CopyToAsync(outputStream, cancellationToken);
                await outputStream.FlushAsync(cancellationToken);
            }
            else
            {
                await using var outputStream = new FileStream(
                    fullPath,
                    FileMode.CreateNew,
                    FileAccess.Write,
                    FileShare.None,
                    bufferSize: 81920,
                    useAsync: true);
                await file.CopyToAsync(outputStream, cancellationToken);
                await outputStream.FlushAsync(cancellationToken);
            }
        }
        catch
        {
            TryDeleteFile(fullPath);
            throw;
        }

        return $"/uploads/{subFolder}/{fileName}";
    }

    private static async Task<bool> IsValidImageSignatureAsync(Stream stream, string extension, CancellationToken cancellationToken)
    {
        var header = new byte[12];
        var totalRead = 0;
        while (totalRead < header.Length)
        {
            var read = await stream.ReadAsync(header.AsMemory(totalRead, header.Length - totalRead), cancellationToken);
            if (read == 0) break;
            totalRead += read;
        }

        return extension switch
        {
            ".jpg" or ".jpeg" => totalRead >= 3 &&
                                 header[0] == 0xFF &&
                                 header[1] == 0xD8 &&
                                 header[2] == 0xFF,
            ".png" => totalRead >= 8 &&
                      header[0] == 0x89 &&
                      header[1] == 0x50 &&
                      header[2] == 0x4E &&
                      header[3] == 0x47 &&
                      header[4] == 0x0D &&
                      header[5] == 0x0A &&
                      header[6] == 0x1A &&
                      header[7] == 0x0A,
            ".webp" => totalRead >= 12 &&
                       header[0] == (byte)'R' &&
                       header[1] == (byte)'I' &&
                       header[2] == (byte)'F' &&
                       header[3] == (byte)'F' &&
                       header[8] == (byte)'W' &&
                       header[9] == (byte)'E' &&
                       header[10] == (byte)'B' &&
                       header[11] == (byte)'P',
            _ => false
        };
    }

    public static bool IsValidReceiptUrl(string? url)
    {
        if (string.IsNullOrWhiteSpace(url)) return true;
        var trimmed = url.Trim();
        if (!trimmed.StartsWith("/uploads/receipts/", StringComparison.OrdinalIgnoreCase)) return false;
        if (trimmed.Contains("..", StringComparison.Ordinal) || trimmed.Contains('\\')) return false;
        var ext = Path.GetExtension(trimmed);
        return !string.IsNullOrWhiteSpace(ext) && AllowedExtensions.Contains(ext);
    }

    public void DeleteLocalFile(string? url)
    {
        if (string.IsNullOrWhiteSpace(url)) return;
        var normalized = url.Trim();
        if (!normalized.StartsWith("/uploads/receipts/", StringComparison.OrdinalIgnoreCase) &&
            !normalized.StartsWith("/uploads/categories/", StringComparison.OrdinalIgnoreCase))
        {
            return;
        }

        var relativeWithinUploads = normalized["/uploads/".Length..]
            .TrimStart('/')
            .Replace('/', Path.DirectorySeparatorChar);

        DeleteWithinRoot(_uploadsRootPath, relativeWithinUploads);
        DeleteWithinRoot(_legacyUploadsRootPath, relativeWithinUploads);
    }

    private static void DeleteWithinRoot(string rootDirectory, string relativePath)
    {
        if (string.IsNullOrWhiteSpace(rootDirectory) || string.IsNullOrWhiteSpace(relativePath)) return;
        var rootWithSep = Path.GetFullPath(rootDirectory).TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
        var fullPath = Path.GetFullPath(Path.Combine(rootDirectory, relativePath));
        if (fullPath.StartsWith(rootWithSep, StringComparison.OrdinalIgnoreCase))
        {
            TryDeleteFile(fullPath);
        }
    }

    private static void TryDeleteFile(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
        catch
        {

        }
    }
}
