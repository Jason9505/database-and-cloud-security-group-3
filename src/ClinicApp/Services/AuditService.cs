using System.Security.Claims;
using ClinicApp.Data;

namespace ClinicApp.Services;

/// <summary>
/// Writes every security-relevant action to BOTH
///   1) the dbo.AuditLog table (append-only, viewable by Admin), and
///   2) the application log file (logs/clinic-YYYYMMDD.log) via Serilog.
/// Never logs passwords or decrypted personal data.
/// </summary>
public class AuditService
{
    private readonly IClinicStore _store;
    private readonly IHttpContextAccessor _http;
    private readonly ILogger<AuditService> _log;

    public AuditService(IClinicStore store, IHttpContextAccessor http, ILogger<AuditService> log)
    {
        _store = store; _http = http; _log = log;
    }

    public async Task LogAsync(string action, string? entityId = null, string? details = null, string? username = null, bool asAuthLogin = false)
    {
        var ctx = _http.HttpContext;
        username ??= ctx?.User.Identity?.Name;
        var ip = ctx?.Connection.RemoteIpAddress?.ToString();
        var role = ctx?.User.FindFirstValue(ClaimTypes.Role);

        _log.LogInformation("AUDIT {Action} user={User} role={Role} entity={EntityId} ip={Ip} details={Details}",
            action, username, role, entityId, ip, details);
        try
        {
            await _store.WriteAuditAsync(username, action, entityId, details, ip, asAuthLogin);
        }
        catch (Exception ex)
        {
            // The file log above still has the event if the DB write fails.
            _log.LogError(ex, "Failed to write audit row for {Action}", action);
        }
    }
}
