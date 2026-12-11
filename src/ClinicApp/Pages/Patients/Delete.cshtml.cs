using ClinicApp.Data;
using ClinicApp.Models;
using ClinicApp.Services;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Patients;

// Access restricted to the "CanDeletePatients" policy (Admin) in Program.cs,
// and in SQL Server only role_clinicadmin may EXECUTE usp_Patient_Delete.
public class DeleteModel : PageModel
{
    private readonly IClinicStore _store;
    private readonly AuditService _audit;
    public DeleteModel(IClinicStore store, AuditService audit) { _store = store; _audit = audit; }

    public PatientDetails Patient { get; private set; } = default!;

    public async Task<IActionResult> OnGetAsync(int id)
    {
        var p = await _store.GetPatientBasicAsync(id);
        if (p is null) return NotFound();
        Patient = p;
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(int id)
    {
        var p = await _store.GetPatientBasicAsync(id);
        if (p is null) return NotFound();
        if (await _store.DeletePatientAsync(id))
        {
            await _audit.LogAsync("PATIENT_DELETE", id.ToString(), $"Deleted {p.FullName}");
            TempData["Message"] = $"Patient {p.FullName} (ID {id}) deleted.";
        }
        return RedirectToPage("Index");
    }
}
