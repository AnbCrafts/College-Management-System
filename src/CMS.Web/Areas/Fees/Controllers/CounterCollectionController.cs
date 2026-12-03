using CMS.Models.Core;
using CMS.Models.Fees;
using CMS.Models.Students;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Fees.Controllers;

[Area("Fees")]
[Authorize]
public sealed class CounterCollectionController : Controller
{
    private readonly ICmsApiClient _api;

    public CounterCollectionController(ICmsApiClient api) => _api = api;

    [HttpGet]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<IActionResult> Index(int? studentId = null, string? search = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Fee Counter Collection & Receipts";
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>($"students?search={Uri.EscapeDataString(search ?? "")}&pageSize=30", ct);
        var selectedId = studentId ?? students.Items.FirstOrDefault()?.StudentId;

        var dues = selectedId.HasValue
            ? await _api.GetAsync<StudentDuesSummaryDto>($"fees/dues?studentId={selectedId.Value}", ct)
            : new StudentDuesSummaryDto();

        var recentPayments = await _api.GetAsync<PagedResult<PaymentRegisterItemDto>>($"fees/payments?studentId={selectedId}&pageSize=15", ct);

        ViewBag.Students = students.Items;
        ViewBag.SelectedStudentId = selectedId;
        ViewBag.Search = search;
        ViewBag.Dues = dues;
        ViewBag.Payments = recentPayments.Items;
        ViewBag.IdempotencyKey = Guid.NewGuid().ToString("N");
        return View();
    }

    [HttpPost]
    [Authorize(Roles = "SA,ACC")]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Collect(CollectCounterPaymentRequest model, CancellationToken ct)
    {
        model.Allocations = model.Allocations.Where(a => a.Amount > 0).ToList();
        model.Amount = model.Allocations.Sum(a => a.Amount);
        try
        {
            var created = await _api.PostAsync<CollectCounterPaymentRequest, PaymentCreatedDto>(
                "fees/payments/collect",
                model,
                model.IdempotencyKey,
                ct);
            TempData["ToastSuccess"] = $"Payment collected! Receipt No: {created.ReceiptNo}";
            return RedirectToAction(nameof(Receipt), new { id = created.PaymentId });
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index), new { studentId = model.StudentId });
        }
    }

    [HttpGet]
    [Authorize(Roles = "SA,MG,ACC,STU,PAR")]
    public async Task<IActionResult> Receipt(long id, CancellationToken ct = default)
    {
        ViewData["Title"] = $"Fee Receipt #{id}";
        var receipt = await _api.GetAsync<PaymentReceiptDto>($"fees/payments/{id}/receipt", ct);
        return View(receipt);
    }

    [HttpGet]
    [Authorize(Roles = "SA,MG,ACC")]
    public async Task<IActionResult> SearchStudentsJson(string? search = null, CancellationToken ct = default)
    {
        var students = await _api.GetAsync<PagedResult<StudentListItemDto>>(
            $"students?search={Uri.EscapeDataString(search ?? "")}&pageSize=30", ct);
        return Json(students.Items);
    }
}
