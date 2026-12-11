using ClinicApp.Models;

namespace ClinicApp.Data;

public interface IClinicStore
{
    // Auth (runs as the clinic_auth SQL login)
    Task<AppUser?> GetUserForLoginAsync(string username);
    Task RecordLoginAsync(int userId, bool success);
    Task ChangePasswordAsync(int userId, string newHash);

    // Patients (runs as the SQL login matching the signed-in user's role)
    Task<IReadOnlyList<PatientListItem>> ListPatientsAsync(string? search);
    Task<PatientDetails?> GetPatientBasicAsync(int id);
    Task<PatientDetails?> GetPatientClinicalAsync(int id);
    Task<int> CreatePatientAsync(NewPatientInput p, int createdBy);
    Task UpdateClinicalNotesAsync(int id, string notes, int updatedBy);
    Task<bool> DeletePatientAsync(int id);

    // Admin
    Task<IReadOnlyList<UserSummary>> ListUsersAsync();
    Task<int> CreateUserAsync(string username, string fullName, string hash, string role);
    Task SetUserActiveAsync(int userId, bool active);
    Task<IReadOnlyList<AuditEntry>> ListAuditAsync(int top);
    Task WriteAuditAsync(string? username, string action, string? entityId, string? details, string? ip, bool asAuthLogin = false);
}
