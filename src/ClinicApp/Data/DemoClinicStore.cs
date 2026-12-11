using System.Collections.Concurrent;
using ClinicApp.Models;
using ClinicApp.Security;

namespace ClinicApp.Data;

/// <summary>
/// IN-MEMORY store for UI preview ONLY when SQL Server is not available.
/// It is refused outside the Development environment (see Program.cs).
/// It does NOT provide any of the database security controls; use the
/// real SQL Server (SqlClinicStore) for the assignment demo and screenshots.
/// </summary>
public class DemoClinicStore : IClinicStore
{
    private readonly ConcurrentDictionary<int, AppUser> _users = new();
    private readonly ConcurrentDictionary<int, (PatientDetails P, int CreatedById)> _patients = new();
    private readonly List<AuditEntry> _audit = new();
    private int _nextPatient = 1000, _nextUser = 1;
    private long _nextAudit = 1;

    public DemoClinicStore()
    {
        AddUser("admin", "System Administrator", "Admin@Clinic2026", Roles.Admin);
        AddUser("dr.tan", "Dr. Tan Wei Ming", "Doctor@Clinic2026", Roles.Doctor);
        AddUser("recep.aisyah", "Nur Aisyah Binti Ali", "Recep@Clinic2026", Roles.Receptionist);
        Seed("Lim Mei Ling", "F", new(1990, 4, 12), "900412-14-5562", "012-3456789", "12, Jalan Ampang, 50450 Kuala Lumpur", "O+", "Penicillin",
             "Mild hypertension. Prescribed amlodipine 5mg OD. Review in 4 weeks.");
        Seed("Muhammad Hafiz Bin Rahman", "M", new(1985, 11, 3), "851103-10-6671", "013-9876543", "45, Jalan SS2/24, 47300 Petaling Jaya", "A+", null, null);
        Seed("Priya a/p Subramaniam", "F", new(2001, 7, 21), "010721-08-1234", "016-2223344", "8, Persiaran Multimedia, 63100 Cyberjaya", "B-", "Peanuts", null);
        Seed("Wong Kah Seng", "M", new(1972, 2, 28), "720228-07-4419", "017-5550101", "3, Lorong Bukit Bintang, 55100 Kuala Lumpur", "AB+", null, null);
    }

    private void AddUser(string u, string name, string pw, string role)
    {
        int id = _nextUser++;
        _users[id] = new AppUser(id, u, name, PasswordHasher.Hash(pw), role, true, 0, null);
    }

    private void Seed(string name, string g, DateTime dob, string ic, string ph, string addr, string? bt, string? al, string? notes)
    {
        int id = _nextPatient++;
        _patients[id] = (new PatientDetails(id, name, g, dob, ic, ph, addr, bt, al, notes, "recep.aisyah", DateTime.UtcNow.AddDays(-3),
                         notes is null ? null : "dr.tan", notes is null ? null : DateTime.UtcNow.AddDays(-1)), 3);
    }

    private static string Mask(string ic) => "XXXXXX-XX-" + ic[^4..];

    public Task<AppUser?> GetUserForLoginAsync(string username) =>
        Task.FromResult(_users.Values.FirstOrDefault(u => u.Username == username));

    public Task RecordLoginAsync(int userId, bool success)
    {
        var u = _users[userId];
        _users[userId] = success
            ? u with { FailedLoginCount = 0, LockoutEndUtc = null }
            : u with { FailedLoginCount = u.FailedLoginCount + 1,
                       LockoutEndUtc = u.FailedLoginCount + 1 >= 5 ? DateTime.UtcNow.AddMinutes(15) : u.LockoutEndUtc };
        return Task.CompletedTask;
    }

    public Task ChangePasswordAsync(int userId, string newHash)
    {
        _users[userId] = _users[userId] with { PasswordHash = newHash };
        return Task.CompletedTask;
    }

    public Task<IReadOnlyList<PatientListItem>> ListPatientsAsync(string? search) =>
        Task.FromResult<IReadOnlyList<PatientListItem>>(_patients.Values.Select(x => x.P)
            .Where(p => string.IsNullOrWhiteSpace(search) || p.FullName.Contains(search.Trim(), StringComparison.OrdinalIgnoreCase))
            .OrderByDescending(p => p.PatientId)
            .Select(p => new PatientListItem(p.PatientId, p.FullName, p.Gender, p.DateOfBirth, Mask(p.ICNumber), p.BloodType, p.CreatedAtUtc))
            .ToList());

    public Task<PatientDetails?> GetPatientBasicAsync(int id) =>
        Task.FromResult(_patients.TryGetValue(id, out var x) ? x.P with { ICNumber = Mask(x.P.ICNumber), ClinicalNotes = null } : null);

    public Task<PatientDetails?> GetPatientClinicalAsync(int id) =>
        Task.FromResult(_patients.TryGetValue(id, out var x) ? x.P : null);

    public Task<int> CreatePatientAsync(NewPatientInput p, int createdBy)
    {
        int id = Interlocked.Increment(ref _nextPatient) - 1;
        string by = _users.TryGetValue(createdBy, out var u) ? u.Username : "?";
        _patients[id] = (new PatientDetails(id, p.FullName.Trim(), p.Gender, p.DateOfBirth!.Value.Date, p.ICNumber, p.Phone, p.Address,
                         p.BloodType, p.Allergies, null, by, DateTime.UtcNow, null, null), createdBy);
        return Task.FromResult(id);
    }

    public Task UpdateClinicalNotesAsync(int id, string notes, int updatedBy)
    {
        if (_patients.TryGetValue(id, out var x))
            _patients[id] = (x.P with { ClinicalNotes = notes, UpdatedBy = _users[updatedBy].Username, UpdatedAtUtc = DateTime.UtcNow }, x.CreatedById);
        return Task.CompletedTask;
    }

    public Task<bool> DeletePatientAsync(int id) => Task.FromResult(_patients.TryRemove(id, out _));

    public Task<IReadOnlyList<UserSummary>> ListUsersAsync() =>
        Task.FromResult<IReadOnlyList<UserSummary>>(_users.Values.OrderBy(u => u.Username)
            .Select(u => new UserSummary(u.UserId, u.Username, u.FullName, u.Role, u.IsActive, u.FailedLoginCount, u.LockoutEndUtc, null, DateTime.UtcNow.AddDays(-7)))
            .ToList());

    public Task<int> CreateUserAsync(string username, string fullName, string hash, string role)
    {
        if (_users.Values.Any(u => u.Username == username)) throw new InvalidOperationException("Username already exists.");
        int id = Interlocked.Increment(ref _nextUser) - 1;
        _users[id] = new AppUser(id, username, fullName, hash, role, true, 0, null);
        return Task.FromResult(id);
    }

    public Task SetUserActiveAsync(int userId, bool active)
    {
        _users[userId] = _users[userId] with { IsActive = active, FailedLoginCount = 0, LockoutEndUtc = null };
        return Task.CompletedTask;
    }

    public Task<IReadOnlyList<AuditEntry>> ListAuditAsync(int top)
    {
        lock (_audit) return Task.FromResult<IReadOnlyList<AuditEntry>>(_audit.OrderByDescending(a => a.AuditId).Take(top).ToList());
    }

    public Task WriteAuditAsync(string? username, string action, string? entityId, string? details, string? ip, bool asAuthLogin = false)
    {
        lock (_audit) _audit.Add(new AuditEntry(_nextAudit++, DateTime.UtcNow, username, action, entityId, details, ip, "(demo)"));
        return Task.CompletedTask;
    }
}
