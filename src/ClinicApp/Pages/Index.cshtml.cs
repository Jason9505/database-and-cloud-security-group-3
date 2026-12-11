using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
namespace ClinicApp.Pages;
public class IndexModel : PageModel
{
    public IActionResult OnGet() => RedirectToPage("/Patients/Index");
}
