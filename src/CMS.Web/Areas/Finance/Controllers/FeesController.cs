using CMS.Models.Core;
using CMS.Models.Fees;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Finance.Controllers;

[Area("Finance")]
[Authorize(Roles = "SA,MG,ACC")]
public sealed class FeesController : Controller
{
    private readonly ICmsApiClient _api;
    public FeesController(ICmsApiClient api) => _api = api;

    public async Task<IActionResult> Index(int? studentId, int page = 1, CancellationToken ct = default)
    {
        try
        {
            var payments = await _api.GetAsync<PagedResult<PaymentRegisterItemDto>>($"fees/payments?page={page}&pageSize=20", ct);
            var refunds = await _api.GetAsync<List<RefundDto>>("fees/refunds", ct) ?? [];
            ViewBag.Payments = payments ?? new PagedResult<PaymentRegisterItemDto>();
            ViewBag.Refunds = refunds;

            if (studentId.HasValue)
            {
                var dues = await _api.GetAsync<StudentDuesSummaryDto>($"fees/dues?studentId={studentId.Value}", ct);
                ViewBag.StudentDues = dues;
                ViewBag.StudentId = studentId.Value;
            }
        }
        catch (ApiClientException ex) { ViewBag.ErrorMsg = ex.Message; ViewBag.TraceId = ex.TraceId; }
        return View();
    }

    [HttpPost]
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
        catch (ApiClientException ex) { TempData["ToastError"] = ex.Message; }
        return RedirectToAction(nameof(Index), new { studentId });
    }

    [HttpGet]
    public async Task<IActionResult> DownloadPayrollCsv(int year = 2026, int month = 12, CancellationToken ct = default)
    {
        var monthStart = $"{year:D4}-{month:D2}-01";
        var bytes = await _api.GetBytesAsync($"reports/payroll-export/csv?monthStart={monthStart}", ct);
        return File(bytes, "text/csv", $"payroll-{year}-{month:D2}.csv");
    }
}
