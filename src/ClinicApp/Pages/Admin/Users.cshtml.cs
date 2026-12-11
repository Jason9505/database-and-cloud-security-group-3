using System.ComponentModel.DataAnnotations;
using ClinicApp.Data;
using ClinicApp.Models;
using ClinicApp.Security;
using ClinicApp.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Admin;

public class UsersModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;
    public UsersModel(IClinicStore store, AuditService audit) { _store = store; _audit = audit; }

    public IReadOnlyList<UserSummary> Users { get; private set; } = [];

    public class NewUserInput
    {
        [Required, StringLength(50, MinimumLength = 3), RegularExpression(@"^[a-zA-Z0-9._]+$", ErrorMessage = "Username: letters, digits, . and _ only.")]
        public string Username { get; set; } = "";
        [Required, StringLength(100, MinimumLength = 2), RegularExpression(@"^[A-Za-z][A-Za-z '\-./@]*$", ErrorMessage = "Invalid name.")]
        [Display(Name = "Full name")]
        public string FullName { get; set; } = "";
        [Required] public string Role { get; set; } = Roles.Receptionist;
        [Required, DataType(DataType.Password), StringLength(128)] public string Password { get; set; } = "";
    }

    [BindProperty] public NewUserInput NewUser { get; set; } = new();

    public async Task OnGetAsync() => Users = await _store.ListUsersAsync();

    public async Task<IActionResult> OnPostCreateAsync()
    {
        if (!Roles.All.Contains(NewUser.Role)) ModelState.AddModelError("NewUser.Role", "Invalid role.");
        if (PasswordHasher.PolicyError(NewUser.Password) is string err) ModelState.AddModelError("NewUser.Password", err);
        if (!ModelState.IsValid) { await OnGetAsync(); return Page(); }
        try
        {
            int id = await _store.CreateUserAsync(NewUser.Username, NewUser.FullName, PasswordHasher.Hash(NewUser.Password), NewUser.Role);
            await _audit.LogAsync("USER_CREATE", id.ToString(), $"{NewUser.Username} as {NewUser.Role}");
            TempData["Message"] = $"Account {NewUser.Username} created.";
        }
        catch (Exception ex) when (ex is InvalidOperationException || ex is Microsoft.Data.SqlClient.SqlException)
        {
            ModelState.AddModelError("", "Could not create the account (username may already exist).");
            await OnGetAsync();
            return Page();
        }
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostToggleAsync(int userId, bool active)
    {
        await _store.SetUserActiveAsync(userId, active);
        await _audit.LogAsync(active ? "USER_ENABLE" : "USER_DISABLE", userId.ToString());
        return RedirectToPage();
    }
}
