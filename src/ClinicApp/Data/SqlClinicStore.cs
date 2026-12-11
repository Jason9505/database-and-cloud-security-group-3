using System.Data;
using System.Security.Claims;
using ClinicApp.Models;
using ClinicApp.Security;
using Microsoft.Data.SqlClient;

namespace ClinicApp.Data;

/// <summary>
/// SQL Server data access. Every call:
///  - executes a STORED PROCEDURE (CommandType.StoredProcedure),
///  - passes all values as typed SqlParameters (never string concatenation),
///  - connects with the least-privileged SQL login for the current user's role.
/// </summary>
public class SqlClinicStore : IClinicStore
{
    private readonly IConfiguration _config;
    private readonly IHttpContextAccessor _http;

    public SqlClinicStore(IConfiguration config, IHttpContextAccessor http)
    {
        _config = config;
        _http = http;
    }

    // ---------- connection selection (DB-level RBAC) ----------
    private string ConnectionStringFor(string name) =>
        _config.GetConnectionString(name)
        ?? throw new InvalidOperationException($"Connection string '{name}' is not configured. See README (user-secrets / IIS environment variables).");

    private SqlConnection AuthConnection() => new(ConnectionStringFor("Auth"));

    private SqlConnection RoleConnection()
    {
        var role = _http.HttpContext?.User.FindFirstValue(ClaimTypes.Role);
        string name = role switch
        {
            Roles.Admin => "Admin",
            Roles.Doctor => "Doctor",
            Roles.Receptionist => "Receptionist",
            _ => throw new UnauthorizedAccessException("No role for current user.")
        };
        return new SqlConnection(ConnectionStringFor(name));
    }

    private static SqlCommand Proc(SqlConnection conn, string name) =>
        new(name, conn) { CommandType = CommandType.StoredProcedure, CommandTimeout = 30 };

    private static object Db(object? v) => v ?? DBNull.Value;
    private static string? Str(SqlDataReader r, string col) => r[col] is DBNull ? null : (string)r[col];
    private static DateTime? Date(SqlDataReader r, string col) => r[col] is DBNull ? null : (DateTime)r[col];

    // ---------- auth ----------
    public async Task<AppUser?> GetUserForLoginAsync(string username)
    {
        await using var conn = AuthConnection();
        await using var cmd = Proc(conn, "dbo.usp_Auth_GetUser");
        cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = username;
        await conn.OpenAsync();
        await using var r = await cmd.ExecuteReaderAsync();
        if (!await r.ReadAsync()) return null;
        return new AppUser((int)r["UserId"], (string)r["Username"], (string)r["FullName"], (string)r["PasswordHash"],
                           (string)r["Role"], (bool)r["IsActive"], (int)r["FailedLoginCount"], Date(r, "LockoutEndUtc"));
    }

    public async Task RecordLoginAsync(int userId, bool success)
    {
        await using var conn = AuthConnection();
        await using var cmd = Proc(conn, "dbo.usp_Auth_RecordLogin");
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@Success", SqlDbType.Bit).Value = success;
        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task ChangePasswordAsync(int userId, string newHash)
    {
        await using var conn = AuthConnection();
        await using var cmd = Proc(conn, "dbo.usp_Auth_ChangePassword");
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@NewPasswordHash", SqlDbType.NVarChar, 256).Value = newHash;
        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    // ---------- patients ----------
    public async Task<IReadOnlyList<PatientListItem>> ListPatientsAsync(string? search)
    {
        var list = new List<PatientListItem>();
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Patient_List");
        cmd.Parameters.Add("@Search", SqlDbType.NVarChar, 100).Value = Db(string.IsNullOrWhiteSpace(search) ? null : search.Trim());
        await conn.OpenAsync();
        await using var r = await cmd.ExecuteReaderAsync();
        while (await r.ReadAsync())
            list.Add(new PatientListItem((int)r["PatientId"], (string)r["FullName"], (string)r["Gender"],
                (DateTime)r["DateOfBirth"], (string)r["ICMasked"], Str(r, "BloodType"), (DateTime)r["CreatedAtUtc"]));
        return list;
    }

    public Task<PatientDetails?> GetPatientBasicAsync(int id) => GetPatient("dbo.usp_Patient_GetBasic", id);
    public Task<PatientDetails?> GetPatientClinicalAsync(int id) => GetPatient("dbo.usp_Patient_GetClinical", id);

    private async Task<PatientDetails?> GetPatient(string proc, int id)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, proc);
        cmd.Parameters.Add("@PatientId", SqlDbType.Int).Value = id;
        await conn.OpenAsync();
        await using var r = await cmd.ExecuteReaderAsync();
        if (!await r.ReadAsync()) return null;
        return new PatientDetails((int)r["PatientId"], (string)r["FullName"], (string)r["Gender"], (DateTime)r["DateOfBirth"],
            Str(r, "ICNumber") ?? "", Str(r, "Phone"), Str(r, "Address"), Str(r, "BloodType"), Str(r, "Allergies"),
            Str(r, "ClinicalNotes"), (string)r["CreatedBy"], (DateTime)r["CreatedAtUtc"], Str(r, "UpdatedBy"), Date(r, "UpdatedAtUtc"));
    }

    public async Task<int> CreatePatientAsync(NewPatientInput p, int createdBy)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Patient_Create");
        cmd.Parameters.Add("@FullName", SqlDbType.NVarChar, 100).Value = p.FullName.Trim();
        cmd.Parameters.Add("@Gender", SqlDbType.Char, 1).Value = p.Gender;
        cmd.Parameters.Add("@DateOfBirth", SqlDbType.Date).Value = p.DateOfBirth!.Value.Date;
        cmd.Parameters.Add("@ICNumber", SqlDbType.NVarChar, 14).Value = p.ICNumber;
        cmd.Parameters.Add("@Phone", SqlDbType.NVarChar, 20).Value = Db(p.Phone);
        cmd.Parameters.Add("@Address", SqlDbType.NVarChar, 300).Value = Db(p.Address);
        cmd.Parameters.Add("@BloodType", SqlDbType.VarChar, 3).Value = Db(p.BloodType);
        cmd.Parameters.Add("@Allergies", SqlDbType.NVarChar, 200).Value = Db(p.Allergies);
        cmd.Parameters.Add("@CreatedBy", SqlDbType.Int).Value = createdBy;
        await conn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task UpdateClinicalNotesAsync(int id, string notes, int updatedBy)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Patient_UpdateClinical");
        cmd.Parameters.Add("@PatientId", SqlDbType.Int).Value = id;
        cmd.Parameters.Add("@ClinicalNotes", SqlDbType.NVarChar, 2000).Value = notes;
        cmd.Parameters.Add("@UpdatedBy", SqlDbType.Int).Value = updatedBy;
        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task<bool> DeletePatientAsync(int id)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Patient_Delete");
        cmd.Parameters.Add("@PatientId", SqlDbType.Int).Value = id;
        await conn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync()) > 0;
    }

    // ---------- admin ----------
    public async Task<IReadOnlyList<UserSummary>> ListUsersAsync()
    {
        var list = new List<UserSummary>();
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_User_List");
        await conn.OpenAsync();
        await using var r = await cmd.ExecuteReaderAsync();
        while (await r.ReadAsync())
            list.Add(new UserSummary((int)r["UserId"], (string)r["Username"], (string)r["FullName"], (string)r["Role"],
                (bool)r["IsActive"], (int)r["FailedLoginCount"], Date(r, "LockoutEndUtc"), Date(r, "LastLoginUtc"), (DateTime)r["CreatedAtUtc"]));
        return list;
    }

    public async Task<int> CreateUserAsync(string username, string fullName, string hash, string role)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_User_Create");
        cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = username;
        cmd.Parameters.Add("@FullName", SqlDbType.NVarChar, 100).Value = fullName;
        cmd.Parameters.Add("@PasswordHash", SqlDbType.NVarChar, 256).Value = hash;
        cmd.Parameters.Add("@Role", SqlDbType.NVarChar, 20).Value = role;
        await conn.OpenAsync();
        return Convert.ToInt32(await cmd.ExecuteScalarAsync());
    }

    public async Task SetUserActiveAsync(int userId, bool active)
    {
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_User_SetActive");
        cmd.Parameters.Add("@UserId", SqlDbType.Int).Value = userId;
        cmd.Parameters.Add("@IsActive", SqlDbType.Bit).Value = active;
        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task<IReadOnlyList<AuditEntry>> ListAuditAsync(int top)
    {
        var list = new List<AuditEntry>();
        await using var conn = RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Audit_List");
        cmd.Parameters.Add("@Top", SqlDbType.Int).Value = top;
        await conn.OpenAsync();
        await using var r = await cmd.ExecuteReaderAsync();
        while (await r.ReadAsync())
            list.Add(new AuditEntry((long)r["AuditId"], (DateTime)r["EventTimeUtc"], Str(r, "Username"), (string)r["Action"],
                Str(r, "EntityId"), Str(r, "Details"), Str(r, "IpAddress"), (string)r["DbLogin"]));
        return list;
    }

    public async Task WriteAuditAsync(string? username, string action, string? entityId, string? details, string? ip, bool asAuthLogin = false)
    {
        await using var conn = asAuthLogin ? AuthConnection() : RoleConnection();
        await using var cmd = Proc(conn, "dbo.usp_Audit_Write");
        cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = Db(username);
        cmd.Parameters.Add("@Action", SqlDbType.NVarChar, 50).Value = action;
        cmd.Parameters.Add("@EntityId", SqlDbType.NVarChar, 50).Value = Db(entityId);
        cmd.Parameters.Add("@Details", SqlDbType.NVarChar, 500).Value = Db(details);
        cmd.Parameters.Add("@IpAddress", SqlDbType.NVarChar, 45).Value = Db(ip);
        await conn.OpenAsync();
        await cmd.ExecuteNonQueryAsync();
    }
}
