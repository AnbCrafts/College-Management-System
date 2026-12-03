using CMS.Business.Abstractions;
using CMS.Business.Modules.Admissions;
using CMS.Business.Modules.Attendance;
using CMS.Business.Modules.Auth;
using CMS.Business.Modules.Faculty;
using CMS.Business.Modules.Masters;
using CMS.Business.Modules.Students;
using CMS.Business.Modules.Timetable;
using CMS.Business.Security;
using CMS.DataAccess.Core;
using CMS.DataAccess.Repositories;
using Microsoft.Extensions.DependencyInjection;

namespace CMS.Business;

public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddCmsPlatformServices(this IServiceCollection services)
    {
        // DataAccess (pure Microsoft.Data.SqlClient, SP-only)
        services.AddSingleton<SqlHelper>();
        services.AddScoped<ISystemRepository, SystemRepository>();
        services.AddScoped<IAuthRepository, AuthRepository>();
        services.AddScoped<IMastersRepository, MastersRepository>();
        services.AddScoped<IAdmissionsRepository, AdmissionsRepository>();
        services.AddScoped<IStudentsRepository, StudentsRepository>();
        services.AddScoped<IFacultyRepository, FacultyRepository>();
        services.AddScoped<ITimetableRepository, TimetableRepository>();
        services.AddScoped<IAttendanceRepository, AttendanceRepository>();

        // Security & Foundation Abstractions
        services.AddSingleton<IPasswordHasher, Pbkdf2PasswordHasher>();
        services.AddSingleton<IJwtTokenService, JwtTokenService>();
        services.AddScoped<IPaymentGateway, FakePaymentGateway>();
        services.AddScoped<INotificationSender, FakeNotificationSender>();

        // Domain Services
        services.AddScoped<IAuthService, AuthService>();
        services.AddScoped<IMastersService, MastersService>();
        services.AddScoped<IAdmissionsService, AdmissionsService>();
        services.AddScoped<IStudentsService, StudentsService>();
        services.AddScoped<IFacultyService, FacultyService>();
        services.AddScoped<ITimetableService, TimetableService>();
        services.AddScoped<IAttendanceService, AttendanceService>();

        return services;
    }
}
