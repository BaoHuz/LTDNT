using Microsoft.Data.SqlClient;

namespace WebApp.Api.Services;

public sealed class SqlConnectionFactory(IConfiguration configuration)
{
    public SqlConnection Create() => new(
        configuration.GetConnectionString("PersonalFinance")
        ?? throw new InvalidOperationException("Missing PersonalFinance connection string."));
}
