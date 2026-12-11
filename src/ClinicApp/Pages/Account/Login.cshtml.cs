using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using ClinicApp.Data;
using ClinicApp.Security;
using ClinicApp.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.AspNetCore.RateLimiting;

namespace ClinicApp.Pages.Account;

[EnableRateLimiting("login")]
public class LoginModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;

    public LoginModel(IClinicStore store, AuditService audit) { _store = store; _audit = audit; }

    public class InputModel
    {
        [Required, StringLength(50, MinimumLength = 3)]
        [RegularExpression(@"^[a-zA-Z0-9._]+$", ErrorMessage = "Invalid username.")]
        public string Username { get; set; } = "";

        [Required, StringLength(128), DataType(DataType.Password)]
        public string Password { get; set; } = "";
    }

    [BindProperty] public InputModel Input { get; set; } = new();
    public string? ErrorMessage { get; set; }

    public void OnGet() { }

    public async Task<IActionResult> OnPostAsync(string? returnUrl = null)
    {
        const string generic = "Invalid username or password.";   // never reveal which one was wrong
        if (!ModelState.IsValid) { ErrorMessage = generic; return Page(); }

        var user = await _store.GetUserForLoginAsync(Input.Username);
        if (user is null)
        {
            PasswordHasher.BurnTime(Input.Password);   // same timing as a real check
            await _audit.LogAsync("LOGIN_FAILED", details: "Unknown username", username: Input.Username, asAuthLogin: true);
            ErrorMessage = generic;
            return Page();
        }

        if (!user.IsActive)
        {
            await _audit.LogAsync("LOGIN_BLOCKED", user.UserId.ToString(), "Account disabled", user.Username, asAuthLogin: true);
            ErrorMessage = generic;
            return Page();
        }

        if (user.LockoutEndUtc is DateTime until && until > DateTime.UtcNow)
        {
            await _audit.LogAsync("LOGIN_BLOCKED", user.UserId.ToString(), "Account locked", user.Username, asAuthLogin: true);
            ErrorMessage = "Account temporarily locked after too many failed attempts. Try again later.";
            return Page();
        }

        if (!PasswordHasher.Verify(Input.Password, user.PasswordHash))
        {
            await _store.RecordLoginAsync(user.UserId, false);
            await _audit.LogAsync("LOGIN_FAILED", user.UserId.ToString(), $"Wrong password (attempt {user.FailedLoginCount + 1})", user.Username, asAuthLogin: true);
            ErrorMessage = generic;
            return Page();
        }

        await _store.RecordLoginAsync(user.UserId, true);

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, user.UserId.ToString()),
            new(ClaimTypes.Name, user.Username),
            new("FullName", user.FullName),
            new(ClaimTypes.Role, user.Role)
        };
        var principal = new ClaimsPrincipal(new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme));
        await HttpContext.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, principal);
        await _audit.LogAsync("LOGIN_SUCCESS", user.UserId.ToString(), $"Role={user.Role}", user.Username, asAuthLogin: true);

        // Only allow local redirects (prevents open-redirect attacks)
        return LocalRedirect(Url.IsLocalUrl(returnUrl) ? returnUrl! : "/Patients");
    }
}
