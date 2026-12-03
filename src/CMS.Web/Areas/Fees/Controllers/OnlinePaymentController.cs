using CMS.Models.Fees;
using CMS.Models.Portal;
using CMS.Web.Services.ApiClient;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace CMS.Web.Areas.Fees.Controllers;

[Area("Fees")]
[Authorize(Roles = "SA,ACC,STU,PAR")]
public sealed class OnlinePaymentController : Controller
{
    private readonly ICmsApiClient _api;

    public OnlinePaymentController(ICmsApiClient api) => _api = api;

    [HttpGet]
    public async Task<IActionResult> Index(int? studentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Online Fee Payment";
        var isParent = User.IsInRole("PAR");
        List<PortalWardDto> wards = [];
        if (isParent)
            wards = await _api.GetAsync<List<PortalWardDto>>("portal/wards", ct);

        int? resolvedStudentId = studentId;
        if (!resolvedStudentId.HasValue && User.IsInRole("STU"))
        {
            var dash = await _api.GetAsync<PortalDashboardDto>("portal/dashboard", ct);
            resolvedStudentId = dash.Student?.StudentId;
        }
        else if (!resolvedStudentId.HasValue && isParent)
        {
            resolvedStudentId = wards.FirstOrDefault()?.StudentId;
        }

        var dues = resolvedStudentId.HasValue || User.IsInRole("STU")
            ? await _api.GetAsync<StudentDuesSummaryDto>(resolvedStudentId.HasValue ? $"fees/dues?studentId={resolvedStudentId.Value}" : "fees/dues", ct)
            : new StudentDuesSummaryDto();

        ViewBag.Wards = wards;
        ViewBag.SelectedStudentId = resolvedStudentId;
        ViewBag.Dues = dues;
        ViewBag.IdempotencyKey = Guid.NewGuid().ToString("N");
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> Initiate(OnlinePaymentInitiateRequest model, CancellationToken ct)
    {
        model.Allocations = model.Allocations.Where(a => a.Amount > 0).ToList();
        model.Amount = model.Allocations.Sum(a => a.Amount);
        model.ReturnUrl = Url.Action(nameof(Callback), "OnlinePayment", new { area = "Fees" }, Request.Scheme) ?? "/Fees/OnlinePayment/Callback";

        try
        {
            var init = await _api.PostAsync<OnlinePaymentInitiateRequest, OnlinePaymentInitiateResponse>(
                "fees/payments/online/initiate",
                model,
                model.IdempotencyKey,
                ct);
            return View("SandboxCheckout", init);
        }
        catch (ApiClientException ex)
        {
            TempData["ToastError"] = ex.Message;
            return RedirectToAction(nameof(Index), new { studentId = model.StudentId });
        }
    }

    [HttpGet]
    public async Task<IActionResult> Callback(string orderId, string status = "Paid", long? paymentId = null, CancellationToken ct = default)
    {
        ViewData["Title"] = "Online Payment Result";
        ViewBag.OrderId = orderId;
        ViewBag.Status = status;
        ViewBag.PaymentId = paymentId;
        if (paymentId.HasValue && status == "Paid")
        {
            var receipt = await _api.GetAsync<PaymentReceiptDto>($"fees/payments/{paymentId.Value}/receipt", ct);
            return RedirectToAction("Receipt", "CounterCollection", new { area = "Fees", id = receipt.PaymentId });
        }
        return View();
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public async Task<IActionResult> SimulateWebhook(long paymentId, string orderId, string provider = "FakeSandbox", string captureStatus = "Captured", CancellationToken ct = default)
    {
        try
        {
            var payload = new PaymentWebhookPayload
            {
                EventId = $"EVT_{Guid.NewGuid():N}"[..20],
                OrderId = orderId,
                TransactionId = $"TXN_{Guid.NewGuid():N}"[..18],
                CaptureStatus = captureStatus
            };

            // Send directly to the API webhook endpoint using HttpClient with X-Webhook-Signature header
            var baseAddr = $"{Request.Scheme}://{Request.Host}";
            var apiClient = HttpContext.RequestServices.GetRequiredService<IHttpClientFactory>().CreateClient("CmsApiPublic");
            using var msg = new HttpRequestMessage(HttpMethod.Post, $"fees/payments/webhook/{Uri.EscapeDataString(provider)}");
            msg.Headers.Add("X-Webhook-Signature", "sandbox-hmac-verified");
            msg.Content = JsonContent.Create(payload);
            var resp = await apiClient.SendAsync(msg, ct);
            resp.EnsureSuccessStatusCode();

            TempData["ToastSuccess"] = captureStatus == "Captured"
                ? "Sandbox payment captured & settled! Receipt generated."
                : "Sandbox payment marked as Failed.";
            return RedirectToAction(nameof(Callback), new { orderId, status = captureStatus == "Captured" ? "Paid" : "Failed", paymentId });
        }
        catch (Exception ex)
        {
            TempData["ToastError"] = $"Webhook simulation failed: {ex.Message}";
            return RedirectToAction(nameof(Index));
        }
    }
}
