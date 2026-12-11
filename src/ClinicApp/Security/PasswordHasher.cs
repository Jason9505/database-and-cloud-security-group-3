using System.Security.Cryptography;
using System.Text.RegularExpressions;

namespace ClinicApp.Security;

/// <summary>
/// Salted PBKDF2-HMAC-SHA512 password hashing (OWASP 2023+ recommendation:
/// 210,000 iterations for SHA-512). Format stored in the DB:
///   PBKDF2-SHA512$iterations$base64(salt)$base64(hash)
/// </summary>
public static class PasswordHasher
{
    private const int Iterations = 210_000;
    private const int SaltSize = 16;   // 128-bit random salt per password
    private const int HashSize = 32;   // 256-bit derived key
    private const string Prefix = "PBKDF2-SHA512";

    // Used when a username does not exist, so the response time is the same
    // as for a wrong password (prevents username enumeration by timing).
    private static readonly string DummyHash = Hash("dummy-password-for-timing");

    public static string Hash(string password)
    {
        byte[] salt = RandomNumberGenerator.GetBytes(SaltSize);
        byte[] hash = Rfc2898DeriveBytes.Pbkdf2(password, salt, Iterations, HashAlgorithmName.SHA512, HashSize);
        return $"{Prefix}${Iterations}${Convert.ToBase64String(salt)}${Convert.ToBase64String(hash)}";
    }

    public static bool Verify(string password, string? stored)
    {
        stored ??= DummyHash;
        var parts = stored.Split('$');
        if (parts.Length != 4 || parts[0] != Prefix || !int.TryParse(parts[1], out int iterations))
            return false;

        byte[] salt = Convert.FromBase64String(parts[2]);
        byte[] expected = Convert.FromBase64String(parts[3]);
        byte[] actual = Rfc2898DeriveBytes.Pbkdf2(password, salt, iterations, HashAlgorithmName.SHA512, expected.Length);

        // Constant-time comparison (prevents timing attacks)
        return CryptographicOperations.FixedTimeEquals(actual, expected);
    }

    public static void BurnTime(string password) => Verify(password, null);

    /// <summary>Password policy: 12+ chars with upper, lower, digit and symbol.</summary>
    public static string? PolicyError(string password)
    {
        if (password.Length < 12) return "Password must be at least 12 characters.";
        if (!Regex.IsMatch(password, "[A-Z]")) return "Password needs an uppercase letter.";
        if (!Regex.IsMatch(password, "[a-z]")) return "Password needs a lowercase letter.";
        if (!Regex.IsMatch(password, "[0-9]")) return "Password needs a digit.";
        if (!Regex.IsMatch(password, "[^A-Za-z0-9]")) return "Password needs a symbol.";
        return null;
    }
}
