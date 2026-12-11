using System.Threading.RateLimiting;
using ClinicApp.Data;
using ClinicApp.Security;
using ClinicApp.Services;
using Microsoft.AspNetCore.Authentication.Cookies;
using Serilog;

var builder = WebApplication.CreateBuilder(args);

// ---------- Application log (file + console) ----------
builder.Host.UseSerilog((ctx, cfg) => cfg
    .ReadFrom.Configuration(ctx.Configuration)
    .Enrich.FromLogContext()
    .WriteTo.Console()
    .WriteTo.File(Path.Combine(ctx.HostingEnvironment.ContentRootPath, "logs", "clinic-.log"),
                  rollingInterval: RollingInterval.Day, retainedFileCountLimit: 90));

// ---------- Data store ----------
builder.Services.AddHttpContextAccessor();
bool useDemo = builder.Configuration.GetValue<bool>("UseDemoStore");
if (useDemo)
{
    if (!builder.Environment.IsDevelopment())
        throw new InvalidOperationException("UseDemoStore is only allowed in Development. Configure SQL Server connection strings.");
    builder.Services.AddSingleton<IClinicStore, DemoClinicStore>();
}
else
{
    builder.Services.AddScoped<IClinicStore, SqlClinicStore>();
}
builder.Services.AddScoped<AuditService>();

// ---------- Authentication: secure cookie ----------
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(o =>
    {
        o.LoginPath = "/Account/Login";
        o.LogoutPath = "/Account/Logout";
        o.AccessDeniedPath = "/Account/AccessDenied";
        o.Cookie.Name = "__Host-Clinic";              // __Host- prefix: Secure, path=/, no Domain
        o.Cookie.HttpOnly = true;                     // not readable by JavaScript (XSS)
        o.Cookie.SecurePolicy = CookieSecurePolicy.Always; // HTTPS only
        o.Cookie.SameSite = SameSiteMode.Strict;      // CSRF defence
        o.ExpireTimeSpan = TimeSpan.FromMinutes(20);  // idle session timeout
        o.SlidingExpiration = true;
    });

// ---------- Authorization: application-level RBAC ----------
builder.Services.AddAuthorization(o =>
{
    o.AddPolicy("CanRegisterPatients", p => p.RequireRole(Roles.Admin, Roles.Receptionist));
    o.AddPolicy("CanDeletePatients", p => p.RequireRole(Roles.Admin));
    o.AddPolicy("ClinicalAccess", p => p.RequireRole(Roles.Doctor));
    o.AddPolicy("AdminOnly", p => p.RequireRole(Roles.Admin));
    // Everything requires login unless explicitly marked anonymous
    o.FallbackPolicy = new Microsoft.AspNetCore.Authorization.AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build();
});

builder.Services.AddRazorPages(o =>
{
    o.Conventions.AllowAnonymousToPage("/Account/Login");
    o.Conventions.AllowAnonymousToPage("/Error");
    o.Conventions.AuthorizePage("/Patients/Create", "CanRegisterPatients");
    o.Conventions.AuthorizePage("/Patients/Delete", "CanDeletePatients");
    o.Conventions.AuthorizeFolder("/Admin", "AdminOnly");
});

// Anti-forgery tokens are on by default for Razor Pages POSTs (CSRF).
builder.Services.AddAntiforgery(o =>
{
    o.Cookie.Name = "__Host-Clinic-AF";
    o.Cookie.SecurePolicy = CookieSecurePolicy.Always;
    o.Cookie.SameSite = SameSiteMode.Strict;
});

// ---------- Brute-force protection on the login form ----------
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.OnRejected = async (ctx, ct) =>
    {
        ctx.HttpContext.Response.ContentType = "text/plain";
        await ctx.HttpContext.Response.WriteAsync("Too many login attempts from your address. Please wait a minute and try again.", ct);
    };
    // Only POSTs (actual login attempts) are limited: 10 per minute per IP address
    o.AddPolicy("login", ctx => !HttpMethods.IsPost(ctx.Request.Method)
        ? RateLimitPartition.GetNoLimiter("get")
        : RateLimitPartition.GetFixedWindowLimiter(
        ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 10, Window = TimeSpan.FromMinutes(1) }));
});

builder.Services.AddHsts(o => { o.MaxAge = TimeSpan.FromDays(365); o.IncludeSubDomains = true; });

var app = builder.Build();

if (useDemo)
    app.Logger.LogWarning("RUNNING WITH IN-MEMORY DEMO STORE - no SQL Server security controls are active.");

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error");   // generic error page, no stack traces to users
    app.UseHsts();                        // Strict-Transport-Security header
}

app.UseHttpsRedirection();               // HTTP -> HTTPS

// ---------- Security headers ----------
app.Use(async (ctx, next) =>
{
    var h = ctx.Response.Headers;
    h["X-Content-Type-Options"] = "nosniff";
    h["X-Frame-Options"] = "DENY";
    h["Referrer-Policy"] = "no-referrer";
    h["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()";
    h["Content-Security-Policy"] = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; frame-ancestors 'none'; form-action 'self'";
    ctx.Response.OnStarting(() =>
    {
        // don't let browsers/proxies cache pages with personal data
        if (!ctx.Response.Headers.ContainsKey("Cache-Control")) ctx.Response.Headers.CacheControl = "no-store";
        return Task.CompletedTask;
    });
    await next();
});

app.UseStaticFiles();
app.UseSerilogRequestLogging();
app.UseRouting();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.MapRazorPages();

app.Run();
