using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.Business.Security;
using CMS.DataAccess.Repositories;
using CMS.Models.Admissions;
using CMS.Models.Core;

namespace CMS.Business.Modules.Admissions;

public interface IAdmissionsService
{
    Task<ApplicationCreatedResponse> SubmitPublicApplicationAsync(PublicApplicationRequest request, Guid? correlationId, CancellationToken ct = default);
    Task<ApplicationDetailDto> SimulateApplicationFeePaymentAsync(int applicationId, Guid? correlationId, CancellationToken ct = default);
    Task<PagedResult<ApplicationListItemDto>> SearchApplicationsAsync(ApplicationSearchFilter filter, CancellationToken ct = default);
    Task<ApplicationDetailDto> GetApplicationDetailAsync(int applicationId, CancellationToken ct = default);
    Task<PublicTrackDto> TrackPublicApplicationAsync(string applicationNo, DateTime dob, CancellationToken ct = default);
    Task TransitionStatusAsync(int applicationId, ApplicationTransitionRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<int> GenerateMeritListAsync(MeritListGenerateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<MeritListHeaderDto>> ListMeritListsAsync(int? programId, int? academicYearId, CancellationToken ct = default);
    Task<MeritListDetailDto> GetMeritListDetailAsync(int meritListId, CancellationToken ct = default);
    Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(int applicationId, ConfirmAdmissionRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class AdmissionsService : IAdmissionsService
{
    private readonly IAdmissionsRepository _repo;
    private readonly IPasswordHasher _hasher;
    private readonly IPaymentGateway _paymentGateway;

    public AdmissionsService(IAdmissionsRepository repo, IPasswordHasher hasher, IPaymentGateway paymentGateway)
    {
        _repo = repo;
        _hasher = hasher;
        _paymentGateway = paymentGateway;
    }

    public async Task<ApplicationCreatedResponse> SubmitPublicApplicationAsync(
        PublicApplicationRequest request, Guid? correlationId, CancellationToken ct = default)
    {
        if (!request.DpdpConsentGiven)
            throw DomainException.Validation("Explicit DPDP Act 2023 consent is required.", "DPDP_CONSENT_REQUIRED", nameof(request.DpdpConsentGiven));

        if (string.IsNullOrWhiteSpace(request.FirstName) || string.IsNullOrWhiteSpace(request.Email) || string.IsNullOrWhiteSpace(request.Mobile))
            throw DomainException.Validation("Applicant name, email, and mobile are required.", "INVALID_INPUT");

        var rawAppToken = _hasher.GenerateOpaqueToken(24);
        var tokenHash = _hasher.HashOpaqueToken(rawAppToken);
        var (appId, appNo) = await _repo.InsertApplicationAsync(request, tokenHash, correlationId, ct);

        return new ApplicationCreatedResponse
        {
            ApplicationId = appId,
            ApplicationNo = appNo,
            Status = "PaymentPending",
            ApplicationToken = rawAppToken
        };
    }

    public async Task<ApplicationDetailDto> SimulateApplicationFeePaymentAsync(
        int applicationId, Guid? correlationId, CancellationToken ct = default)
    {
        var detail = await _repo.GetApplicationDetailAsync(applicationId, ct)
            ?? throw DomainException.NotFound("Application not found.");

        if (detail.Application.Status == "PaymentPending")
        {
            var order = await _paymentGateway.CreateOrderAsync(
                new PaymentInitiationRequest(
                    "Application",
                    applicationId,
                    500m,
                    "INR",
                    "/Admission/PublicApply",
                    $"{detail.Application.FirstName} {detail.Application.LastName}",
                    detail.Application.Email,
                    detail.Application.Mobile),
                ct);

            await _repo.TransitionStatusAsync(
                applicationId,
                "Submitted",
                $"Application fee paid via {order.ProviderName} ({order.GatewayOrderId})",
                detail.Application.RowVersion,
                null,
                "PaymentGatewayStub",
                correlationId,
                ct);
        }

        return (await _repo.GetApplicationDetailAsync(applicationId, ct))!;
    }

    public Task<PagedResult<ApplicationListItemDto>> SearchApplicationsAsync(ApplicationSearchFilter filter, CancellationToken ct = default) =>
        _repo.SearchApplicationsAsync(filter, ct);

    public async Task<ApplicationDetailDto> GetApplicationDetailAsync(int applicationId, CancellationToken ct = default) =>
        await _repo.GetApplicationDetailAsync(applicationId, ct)
        ?? throw DomainException.NotFound("Application not found.");

    public async Task<PublicTrackDto> TrackPublicApplicationAsync(string applicationNo, DateTime dob, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(applicationNo))
            throw DomainException.Validation("Application number is required.", "INVALID_INPUT", nameof(applicationNo));

        return await _repo.TrackPublicApplicationAsync(applicationNo, dob, ct)
            ?? throw DomainException.NotFound("No matching application found for the provided ApplicationNo and DOB.");
    }

    public Task TransitionStatusAsync(
        int applicationId, ApplicationTransitionRequest request, int userId, string actingUserName,
        Guid? correlationId, CancellationToken ct = default) =>
        _repo.TransitionStatusAsync(applicationId, request.ToStatus, request.Remarks, request.RowVersion, userId, actingUserName, correlationId, ct);

    public Task<int> GenerateMeritListAsync(
        MeritListGenerateRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var criteriaJson = JsonSerializer.Serialize(new
        {
            prevMarksWeight = request.MarksWeight,
            marksWeight = request.MarksWeight,
            entranceWeight = request.EntranceWeight
        });
        return _repo.GenerateMeritListAsync(request.ProgramId, request.AcademicYearId, criteriaJson, request.Status, userId, actingUserName, correlationId, ct);
    }

    public Task<List<MeritListHeaderDto>> ListMeritListsAsync(int? programId, int? academicYearId, CancellationToken ct = default) =>
        _repo.ListMeritListsAsync(programId, academicYearId, ct);

    public async Task<MeritListDetailDto> GetMeritListDetailAsync(int meritListId, CancellationToken ct = default) =>
        await _repo.GetMeritListDetailAsync(meritListId, ct)
        ?? throw DomainException.NotFound("Merit list not found.");

    public Task<ConfirmAdmissionResponse> ConfirmToStudentAsync(
        int applicationId, ConfirmAdmissionRequest request, int userId, string actingUserName,
        Guid? correlationId, CancellationToken ct = default)
    {
        var tempPwd = string.IsNullOrWhiteSpace(request.TemporaryPassword) ? "Cms@12345" : request.TemporaryPassword;
        var hash = _hasher.HashPassword(tempPwd);
        return _repo.ConfirmToStudentAsync(applicationId, request.BatchId, request.SectionId, hash, tempPwd, userId, actingUserName, correlationId, ct);
    }
}
