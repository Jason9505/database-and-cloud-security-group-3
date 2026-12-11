using ClinicApp.Data;
using ClinicApp.Models;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace ClinicApp.Pages.Admin;

public class AuditModel : PageModel
{
    private readonly IClinicStore _store;
    public AuditModel(IClinicStore store) => _store = store;
    public IReadOnlyList<AuditEntry> Entries { get; private set; } = [];
    public async Task OnGetAsync() => Entries = await _store.ListAuditAsync(200);
}
