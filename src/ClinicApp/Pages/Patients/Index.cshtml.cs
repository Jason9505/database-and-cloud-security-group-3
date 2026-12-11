using ClinicApp.Data;
using ClinicApp.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Patients;

public class IndexModel : PageModel
{
    private readonly IClinicStore _store;
    public IndexModel(IClinicStore store) => _store = store;

    public IReadOnlyList<PatientListItem> Patients { get; private set; } = [];
    public string? Search { get; private set; }

    public async Task OnGetAsync(string? search)
    {
        Search = search is { Length: > 100 } ? search[..100] : search;
        Patients = await _store.ListPatientsAsync(Search);
    }
}
