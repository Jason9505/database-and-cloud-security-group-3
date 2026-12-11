using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using ClinicApp.Data;
using ClinicApp.Models;
using ClinicApp.Security;
using ClinicApp.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Patients;

public class DetailsModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;
    private readonly IAuthorizationService _authz;
    public DetailsModel(IClinicStore store, AuditService audit, IAuthorizationService authz) { _store = store; _audit = audit; _authz = authz; }

    public PatientDetails Patient { get; private set; } = default!;
    public bool IsClinical { get; private set; }

    [BindProperty, StringLength(2000)]
    [RegularExpression(@"^[^<>]*$", ErrorMessage = "Angle brackets are not allowed.")]
    public string? Notes { get; set; }

    public async Task<IActionResult> OnGetAsync(int id)
    {
        IsClinical = User.IsInRole(Roles.Doctor);
        var p = IsClinical ? await _store.GetPatientClinicalAsync(id) : await _store.GetPatientBasicAsync(id);
        if (p is null) return NotFound();
        Patient = p;
        Notes = p.ClinicalNotes;
        await _audit.LogAsync(IsClinical ? "PATIENT_VIEW_CLINICAL" : "PATIENT_VIEW", id.ToString());
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(int id)
    {
        // Server-side role check: hiding the form is not enough
        if (!(await _authz.AuthorizeAsync(User, "ClinicalAccess")).Succeeded) return Forbid();
        if (!ModelState.IsValid) return await OnGetAsync(id);

        int userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        await _store.UpdateClinicalNotesAsync(id, Notes ?? "", userId);
        await _audit.LogAsync("PATIENT_NOTES_UPDATE", id.ToString());
        TempData["Message"] = "Clinical notes saved.";
        return RedirectToPage(new { id });
    }
}
