using CMS.Models.Core;
using CMS.Models.Fees;
using CMS.Models.Masters;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Finance.Controllers;

[Area("Finance")]
[Authorize(Roles = "SA,MG,ACC,RG")]
public sealed class FeesController : Controller
{
    private readonly ICmsApiClient _api;
    public FeesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(
        int? studentId,
        int? structureId = null,
        int page = 1,
        int demandsPage = 1,
        int studentPayPage = 1,
        CancellationToken ct = default)
    {
        try
        {
            var canViewLedgerReports = User.IsInRole("SA") || User.IsInRole("MG") || User.IsInRole("ACC");
            var payments = canViewLedgerReports
                ? await _api.GetAsync<PagedResult<PaymentRegisterItemDto>>($"fees/payments?page={Math.Max(1, page)}&pageSize=20", ct)
                : new PagedResult<PaymentRegisterItemDto> { Page = 1, PageSize = 20 };
            var refunds = canViewLedgerReports
                ? await _api.GetAsync<List<RefundDto>>("fees/refunds", ct) ?? []
                : [];
            var heads = await _api.GetAllPagesAsync<FeeHeadDto>("fees/heads", ct: ct);
            var structures = await _api.GetAsync<List<FeeStructureDto>>("fees/structures", ct) ?? [];
            var selStructureId = structureId ?? structures.FirstOrDefault()?.FeeStructureId;
            var structureDetail = selStructureId.HasValue ? await _api.GetAsync<FeeStructureWithDetailsDto>($"fees/structures/{selStructureId.Value}", ct) : null;
            var demands = await _api.GetAsync<PagedResult<StudentFeeDemandItemDto>>($"fees/demands?page={Math.Max(1, demandsPage)}&pageSize=20", ct);
            var concessions = await _api.GetAsync<List<ConcessionDto>>("fees/concessions", ct) ?? [];
            var lateRules = canViewLedgerReports
                ? await _api.GetAsync<List<LateFeeRuleDto>>("fees/late-fee-rules", ct) ?? []
                : [];
            var daily = canViewLedgerReports
                ? await _api.GetAsync<List<DailyCollectionReportRow>>("fees/reports/daily-collection", ct) ?? []
                : [];
            var headWise = canViewLedgerReports
                ? await _api.GetAsync<List<HeadWiseReportRow>>("fees/reports/head-wise", ct) ?? []
                : [];
            var defaulters = canViewLedgerReports
                ? await _api.GetAsync<List<DefaulterReportRow>>("fees/reports/defaulters?overdueOnly=false", ct) ?? []
                : [];
            var programs = await _api.GetAllPagesAsync<ProgramDto>("masters/programs", ct: ct);
            var years = (await _api.GetAsync<PagedResult<AcademicYearDto>>("masters/academic-years?pageSize=20", ct))?.Items ?? [];
            var students = await _api.GetAllPagesAsync<StudentListItemDto>("students", ct: ct);

            ViewBag.Payments = payments ?? new PagedResult<PaymentRegisterItemDto> { Page = Math.Max(1, page), PageSize = 20 };
            ViewBag.Refunds = refunds;
            ViewBag.Heads = heads;
            ViewBag.Structures = structures;
            ViewBag.StructureDetail = structureDetail;
            ViewBag.DemandsPage = demands ?? new PagedResult<StudentFeeDemandItemDto> { Page = Math.Max(1, demandsPage), PageSize = 20 };
            ViewBag.Demands = ViewBag.DemandsPage.Items;
            ViewBag.Concessions = concessions;
            ViewBag.LateRules = lateRules;
            ViewBag.DailyReport = daily;
            ViewBag.HeadWiseReport = headWise;
            ViewBag.Defaulters = defaulters;
            ViewBag.Programs = programs;
            ViewBag.Years = years;
            ViewBag.Students = students;

            if (studentId.HasValue)
            {
                var dues = await _api.GetAsync<StudentDuesSummaryDto>($"fees/dues?studentId={studentId.Value}", ct);
                var studentDemands = await _api.GetAllPagesAsync<StudentFeeDemandItemDto>($"fees/demands?studentId={studentId.Value}", ct: ct);
                var studentPayments = canViewLedgerReports
                    ? await _api.GetAsync<PagedResult<PaymentRegisterItemDto>>($"fees/payments?studentId={studentId.Value}&page={Math.Max(1, studentPayPage)}&pageSize=15", ct)
                    : new PagedResult<PaymentRegisterItemDto> { Page = 1, PageSize = 15 };
                ViewBag.StudentDues = dues;
                ViewBag.StudentAllDemands = studentDemands;
                ViewBag.StudentPayments = studentPayments ?? new PagedResult<PaymentRegisterItemDto> { Page = Math.Max(1, studentPayPage), PageSize = 15 };
                ViewBag.StudentId = studentId.Value;
            }
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CollectCounter(int studentId, long demandId, decimal amount, string paymentMode = "Cash", string? referenceNo = null, CancellationToken ct = default)
    {
        try
        {
            var req = new CollectCounterPaymentRequest
            {
                StudentId = studentId,
                Amount = amount,
                Mode = paymentMode,
                Allocations = [new PaymentAllocationItem { DemandId = demandId, Amount = amount }]
            };
            var res = await _api.PostAsync<PaymentCreatedDto>("fees/payments/collect", req, ct, Guid.NewGuid().ToString("N"));
            TempData["ToastSuccess"] = $"Payment collected! Receipt: {res?.ReceiptNo}";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { studentId });
    }

    [HttpGet]
    public async Task<IActionResult> Receipt(long id, CancellationToken ct)
    {
        var receipt = await _api.GetAsync<PaymentReceiptDto>($"fees/payments/{id}/receipt", ct);
        return View(receipt);
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> InitiateOnline(int studentId, long demandId, decimal amount, CancellationToken ct)
    {
        try
        {
            var res = await _api.PostAsync<OnlinePaymentInitiateResponse>("fees/payments/online/initiate",
                new OnlinePaymentInitiateRequest { StudentId = studentId, Amount = amount, ReturnUrl = "/Finance/Fees", Allocations = [new PaymentAllocationItem { DemandId = demandId, Amount = amount }] },
                ct, Guid.NewGuid().ToString("N"));
            TempData["ToastSuccess"] = $"Online order {res?.GatewayOrderId} initiated ({res?.Status}).";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { studentId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveHead(string code, string name, string headType = "Tuition", CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("fees/heads", new { code, name, headType }, ct); TempData["ToastSuccess"] = $"Fee head '{code}' saved."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStructure(int programId, int academicYearId, string name, byte yearNo = 1, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("fees/structures", new { programId, academicYearId, yearNo, category = "GEN", name }, ct); TempData["ToastSuccess"] = "Fee structure saved."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteStructure(int id, CancellationToken ct)
    {
        try { await _api.DeleteAsync<object?>($"fees/structures/{id}", ct); TempData["ToastSuccess"] = "Fee structure deleted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveStructureDetail(int feeStructureId, int feeHeadId, decimal amount, DateTime dueDate, byte term = 1, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("fees/structures/details", new { feeStructureId, feeHeadId, term, amount, dueDate }, ct); TempData["ToastSuccess"] = "Fee structure line saved."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { structureId = feeStructureId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DeleteStructureDetail(int detailId, int structureId, CancellationToken ct)
    {
        try { await _api.DeleteAsync<object?>($"fees/structures/details/{detailId}", ct); TempData["ToastSuccess"] = "Structure line deleted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { structureId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> GenerateDemands(int academicYearId, int programId, byte term = 1, CancellationToken ct = default)
    {
        try { await _api.PostAsync<object?>("fees/demands/generate", new { academicYearId, programId, term }, ct); TempData["ToastSuccess"] = $"Term {term} fee demands generated."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> AddStudentDemand(
        int studentId,
        int feeHeadId,
        int academicYearId,
        byte term,
        decimal amount,
        DateTime dueDate,
        string sourceType = "Misc",
        string? remarks = null,
        CancellationToken ct = default)
    {
        try
        {
            await _api.PostAsync<object?>("fees/demands/manual", new CreateManualFeeDemandRequest
            {
                StudentId = studentId,
                FeeHeadId = feeHeadId,
                AcademicYearId = academicYearId,
                Term = term,
                Amount = amount,
                DueDate = dueDate,
                SourceType = sourceType,
                Remarks = remarks
            }, ct);
            TempData["ToastSuccess"] = $"Fee demand (₹{amount:N2}) added for Term {term}.";
        }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { studentId });
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> CreateConcession(int studentId, int feeHeadId, int academicYearId, decimal amountOrPercent, bool isPercent, string reason, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("fees/concessions", new { studentId, feeHeadId, academicYearId, type = "Scholarship", amountOrPercent, isPercent, reason }, ct); TempData["ToastSuccess"] = "Concession submitted."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,RG")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideConcession(int id, string decision, CancellationToken ct)
    {
        try { await _api.PatchAsync<object?>($"fees/concessions/{id}/decision", new { decision }, ct); TempData["ToastSuccess"] = $"Concession #{id} {decision}."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SaveLateFeeRule(int academicYearId, int graceDays, decimal rateValue, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>("fees/late-fee-rules", new { academicYearId, graceDays, calculationType = "FixedPerDay", rateValue, isActive = true }, ct); TempData["ToastSuccess"] = "Late fee rule saved."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ApplyLateFees(int academicYearId, CancellationToken ct)
    {
        try { await _api.PostAsync<object?>($"fees/late-fee-rules/apply?academicYearId={academicYearId}", new { }, ct); TempData["ToastSuccess"] = "Late fees applied."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,MG,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> DecideRefund(int id, string decision, CancellationToken ct)
    {
        try { await _api.PatchAsync<object?>($"fees/refunds/{id}/decision", new { decision }, ct); TempData["ToastSuccess"] = $"Refund #{id} {decision}."; }
        catch (ApiClientException ex) when (ex.StatusCode != System.Net.HttpStatusCode.Unauthorized) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index));
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> ExportTally(DateTime fromDate, DateTime toDate, CancellationToken ct)
    {
        var res = await _api.PostAsync<TallyExportResultDto>("fees/export/tally", new { fromDate, toDate, exportType = "TallyXml" }, ct);
        return File(System.Text.Encoding.UTF8.GetBytes(res?.XmlContent ?? ""), "application/xml", res?.FileName ?? "tally-export.xml");
    }

    [HttpGet]
    public async Task<IActionResult> DownloadPayrollCsv(int year = 2026, int month = 12, CancellationToken ct = default)
    {
        var bytes = await _api.GetBytesAsync($"reports/payroll-export/csv?year={year}&month={month}", ct);
        return File(bytes, "text/csv", $"payroll-{year}-{month:D2}.csv");
    }
}
