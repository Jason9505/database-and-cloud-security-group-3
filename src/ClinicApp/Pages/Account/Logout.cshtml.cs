using ClinicApp.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Account;

public class LogoutModel : PageModel
{
    private readonly AuditService _audit;
    public LogoutModel(AuditService audit) => _audit = audit;

    public IActionResult OnGet() => RedirectToPage("/Patients/Index");   // logout only via POST (CSRF-safe)

    public async Task<IActionResult> OnPostAsync()
    {
        await _audit.LogAsync("LOGOUT");
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        return RedirectToPage("/Account/Login");
    }
}
