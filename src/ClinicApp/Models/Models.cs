using System.ComponentModel.DataAnnotations;

namespace ClinicApp.Models;

public record AppUser(int UserId, string Username, string FullName, string PasswordHash, string Role,
                      bool IsActive, int FailedLoginCount, DateTime? LockoutEndUtc);

public record UserSummary(int UserId, string Username, string FullName, string Role, bool IsActive,
                          int FailedLoginCount, DateTime? LockoutEndUtc, DateTime? LastLoginUtc, DateTime CreatedAtUtc);

public record PatientListItem(int PatientId, string FullName, string Gender, DateTime DateOfBirth,
                              string ICMasked, string? BloodType, DateTime CreatedAtUtc);

public record PatientDetails(int PatientId, string FullName, string Gender, DateTime DateOfBirth,
                             string ICNumber, string? Phone, string? Address, string? BloodType,
                             string? Allergies, string? ClinicalNotes, string CreatedBy, DateTime CreatedAtUtc,
                             string? UpdatedBy, DateTime? UpdatedAtUtc);

public record AuditEntry(long AuditId, DateTime EventTimeUtc, string? Username, string Action,
                         string? EntityId, string? Details, string? IpAddress, string DbLogin);

/// <summary>Input model with server-side validation rules (whitelist style).</summary>
public class NewPatientInput
{
    [Required, StringLength(100, MinimumLength = 2)]
    [RegularExpression(@"^[A-Za-z][A-Za-z '\-./@]*$", ErrorMessage = "Name may contain letters, spaces and ' - . / @ only.")]
    [Display(Name = "Full name")]
    public string FullName { get; set; } = "";

    [Required, RegularExpression("^[MF]$", ErrorMessage = "Select a gender.")]
    public string Gender { get; set; } = "";

    [Required, DataType(DataType.Date), Display(Name = "Date of birth")]
    public DateTime? DateOfBirth { get; set; }

    [Required, Display(Name = "IC number (MyKad)")]
    [RegularExpression(@"^\d{6}-\d{2}-\d{4}$", ErrorMessage = "Use the format 900101-14-1234.")]
    public string ICNumber { get; set; } = "";

    [RegularExpression(@"^0\d{1,2}-?\d{7,8}$", ErrorMessage = "Use a Malaysian phone number, e.g. 012-3456789.")]
    public string? Phone { get; set; }

    [StringLength(300)]
    [RegularExpression(@"^[A-Za-z0-9 ,.\-/#'()]*$", ErrorMessage = "Address contains characters that are not allowed.")]
    public string? Address { get; set; }

    [RegularExpression("^(A|B|AB|O)[+-]$", ErrorMessage = "Invalid blood type.")]
    [Display(Name = "Blood type")]
    public string? BloodType { get; set; }

    [StringLength(200)]
    [RegularExpression(@"^[A-Za-z0-9 ,.\-/()]*$", ErrorMessage = "Allergies contains characters that are not allowed.")]
    public string? Allergies { get; set; }
}
