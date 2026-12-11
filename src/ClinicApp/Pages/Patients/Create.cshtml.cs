using System.Security.Claims;
using ClinicApp.Data;
using ClinicApp.Models;
using ClinicApp.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Patients;

public class CreateModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;
    public CreateModel(IClinicStore store, AuditService audit) { _store = store; _audit = audit; }

    [BindProperty] public NewPatientInput Input { get; set; } = new();

    public void OnGet() { }

    public async Task<IActionResult> OnPostAsync()
    {
        if (Input.DateOfBirth is DateTime dob && (dob.Date > DateTime.Today || dob.Year < 1900))
            ModelState.AddModelError("Input.DateOfBirth", "Date of birth is not valid.");
        if (!ModelState.IsValid) return Page();

        int userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        int id = await _store.CreatePatientAsync(Input, userId);
        await _audit.LogAsync("PATIENT_CREATE", id.ToString(), $"Registered {Input.FullName}");
        TempData["Message"] = $"Patient {Input.FullName} registered (ID {id}).";
        return RedirectToPage("Index");
    }
}
