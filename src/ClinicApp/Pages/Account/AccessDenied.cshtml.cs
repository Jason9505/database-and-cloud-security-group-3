using ClinicApp.Services;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Account;

public class AccessDeniedModel : PageModel
{
    private readonly AuditService _audit;
    public AccessDeniedModel(AuditService audit) => _audit = audit;

    public async Task OnGetAsync(string? returnUrl = null)
    {
        Response.StatusCode = 403;
        var path = returnUrl is not null && returnUrl.Length > 200 ? returnUrl[..200] : returnUrl;
        await _audit.LogAsync("ACCESS_DENIED", details: path);
    }
}
