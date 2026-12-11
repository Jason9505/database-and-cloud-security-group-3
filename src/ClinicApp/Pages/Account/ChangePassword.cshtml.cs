using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using ClinicApp.Data;
using ClinicApp.Security;
using ClinicApp.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Account;

public class ChangePasswordModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;
    public ChangePasswordModel(IClinicStore store, AuditService audit) { _store = store; _audit = audit; }

    [BindProperty, Required, DataType(DataType.Password), StringLength(128)] public string CurrentPassword { get; set; } = "";
    [BindProperty, Required, DataType(DataType.Password), StringLength(128)] public string NewPassword { get; set; } = "";
    [BindProperty, Required, DataType(DataType.Password), Compare(nameof(NewPassword), ErrorMessage = "Passwords do not match.")]
    public string ConfirmPassword { get; set; } = "";

    public void OnGet() { }

    public async Task<IActionResult> OnPostAsync()
    {
        if (PasswordHasher.PolicyError(NewPassword) is string err) ModelState.AddModelError(nameof(NewPassword), err);
        if (!ModelState.IsValid) return Page();

        var user = await _store.GetUserForLoginAsync(User.Identity!.Name!);
        if (user is null || !PasswordHasher.Verify(CurrentPassword, user.PasswordHash))
        {
            ModelState.AddModelError(nameof(CurrentPassword), "Current password is incorrect.");
            await _audit.LogAsync("PASSWORD_CHANGE_FAILED", asAuthLogin: true);
            return Page();
        }

        await _store.ChangePasswordAsync(user.UserId, PasswordHasher.Hash(NewPassword));
        await _audit.LogAsync("PASSWORD_CHANGED", user.UserId.ToString(), asAuthLogin: true);
        TempData["Message"] = "Password updated.";
        return RedirectToPage("/Patients/Index");
    }
}
