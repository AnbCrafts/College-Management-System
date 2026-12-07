using CMS.Business.Abstractions;
using CMS.Business.Integrations;
using CMS.Business.Modules.Admissions;
using CMS.Business.Modules.Attendance;
using CMS.Business.Modules.Auth;
using CMS.Business.Modules.Communication;
using CMS.Business.Modules.Exams;
using CMS.Business.Modules.Faculty;
using CMS.Business.Modules.Fees;
using CMS.Business.Modules.Files;
using CMS.Business.Modules.HostelTransport;
using CMS.Business.Modules.Library;
using CMS.Business.Modules.Masters;
using CMS.Business.Modules.Platform;
using CMS.Business.Modules.Portal;
using CMS.Business.Modules.ReportsAudit;
using CMS.Business.Modules.Students;
using CMS.Business.Modules.Timetable;
using CMS.Business.Security;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using Microsoft.Extensions.DependencyInjection;

namespace CMS.Business;

public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddCmsPlatformServices(this IServiceCollection services)
    {
        services.AddMemoryCache();
        services.AddHttpClient("CmsSms").AddStandardResilienceHandler();
        services.AddHttpClient("CmsRazorpay").AddStandardResilienceHandler();
        services.AddHttpClient("CmsStripe").AddStandardResilienceHandler();

        // Multi-tenant per-request execution context
        services.AddScoped<ITenantContext, TenantContext>();

        // DataAccess (pure Microsoft.Data.SqlClient, SP-only; scoped so SqlHelper shares ITenantContext)
        services.AddScoped<SqlHelper>();
        services.AddScoped<IPlatformRepository, PlatformRepository>();
        services.AddScoped<ISystemRepository, SystemRepository>();
        services.AddScoped<IAuthRepository, AuthRepository>();
        services.AddScoped<IMastersRepository, MastersRepository>();
        services.AddScoped<IAdmissionsRepository, AdmissionsRepository>();
        services.AddScoped<IStudentsRepository, StudentsRepository>();
        services.AddScoped<IFacultyRepository, FacultyRepository>();
        services.AddScoped<ITimetableRepository, TimetableRepository>();
        services.AddScoped<IAttendanceRepository, AttendanceRepository>();
        services.AddScoped<IFeesRepository, FeesRepository>();
        services.AddScoped<IExamsRepository, ExamsRepository>();
        services.AddScoped<IPortalRepository, PortalRepository>();
        services.AddScoped<IHostelTransportRepository, HostelTransportRepository>();
        services.AddScoped<ILibraryRepository, LibraryRepository>();
        services.AddScoped<ICommunicationRepository, CommunicationRepository>();
        services.AddScoped<IReportsAuditRepository, ReportsAuditRepository>();

        // Security & Foundation Abstractions
        services.AddSingleton<IPasswordHasher, Pbkdf2PasswordHasher>();
        services.AddSingleton<IJwtTokenService, JwtTokenService>();
        services.AddSingleton<IFileStorage, LocalTenantFileStorage>();
        services.AddSingleton<IMalwareScanner, BasicSignatureMalwareScanner>();
        services.AddScoped<IPaymentGateway, RazorpayPaymentGateway>();
        services.AddScoped<IStripeOnboardingGateway, StripeOnboardingGateway>();
        services.AddScoped<INotificationSender, ConfigurableNotificationSender>();
        services.AddScoped<IPlatformService, PlatformService>();
        services.AddScoped<IFileStorageService, FileStorageService>();

        // Domain Services
        services.AddScoped<IAuthService, AuthService>();
        services.AddScoped<IMastersService, MastersService>();
        services.AddScoped<IAdmissionsService, AdmissionsService>();
        services.AddScoped<IStudentsService, StudentsService>();
        services.AddScoped<IFacultyService, FacultyService>();
        services.AddScoped<ITimetableService, TimetableService>();
        services.AddScoped<IAttendanceService, AttendanceService>();
        services.AddScoped<IFeesService, FeesService>();
        services.AddScoped<IExamsService, ExamsService>();
        services.AddScoped<IPortalService, PortalService>();
        services.AddScoped<IHostelTransportService, HostelTransportService>();
        services.AddScoped<ILibraryService, LibraryService>();
        services.AddScoped<ICommunicationService, CommunicationService>();
        services.AddScoped<IReportsAuditService, ReportsAuditService>();

        return services;
    }
}
