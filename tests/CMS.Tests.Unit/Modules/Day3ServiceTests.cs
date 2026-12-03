using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Exams;
using CMS.Business.Modules.Fees;
using CMS.Business.Modules.Portal;
using CMS.DataAccess.Repositories;
using CMS.Models.Core;
using CMS.Models.Exams;
using CMS.Models.Fees;
using CMS.Models.Portal;
using Moq;
using Xunit;

namespace CMS.Tests.Unit.Modules;

public sealed class Day3ServiceTests
{
    [Fact]
    public async Task Webhook_MissingSignature_PersistsFailureAndThrows401()
    {
        var feesRepo = new Mock<IFeesRepository>();
        var mastersRepo = new Mock<IMastersRepository>();
        feesRepo.Setup(r => r.ProcessWebhookAsync(
                "FakeSandbox", "EVT1", It.IsAny<string>(), false, "ORD1", null, "Captured", "WebhookHandler", null, It.IsAny<CancellationToken>()))
            .ReturnsAsync(new WebhookProcessResultDto { EventId = 99, Outcome = "InvalidSignature" });

        var sut = new FeesService(feesRepo.Object, mastersRepo.Object, new FakePaymentGateway());

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.ProcessWebhookAsync("FakeSandbox", "{\"eventId\":\"EVT1\",\"orderId\":\"ORD1\"}", null, null, TestContext.Current.CancellationToken));

        Assert.Equal(401, ex.StatusCode);
        Assert.Equal("INVALID_WEBHOOK_SIGNATURE", ex.Code);
        feesRepo.VerifyAll();
    }

    [Fact]
    public async Task CollectCounterPayment_EmptyAllocations_Throws400()
    {
        var sut = new FeesService(new Mock<IFeesRepository>().Object, new Mock<IMastersRepository>().Object, new FakePaymentGateway());

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.CollectCounterPaymentAsync(
                new CollectCounterPaymentRequest { StudentId = 1, Amount = 1000m, Mode = "Cash", Allocations = [] },
                null, 1, "ACC", "acc.neha", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("ALLOCATIONS_REQUIRED", ex.Code);
    }

    [Fact]
    public async Task CollectCounterPayment_IdempotencyReplay_ReturnsCachedWithoutInsert()
    {
        var cached = new PaymentCreatedDto { PaymentId = 42, ReceiptNo = "RCP-2627-000042", Status = "Success", TotalAmount = 5000m };
        var feesRepo = new Mock<IFeesRepository>();
        feesRepo.Setup(r => r.BeginIdempotencyAsync("KEY-1", It.IsAny<string>(), 1, It.IsAny<string>(), "acc.neha", null, It.IsAny<CancellationToken>()))
            .ReturnsAsync(new IdempotencyBeginResult { Outcome = "Replay", ResponseStatusCode = 201, ResponseBody = JsonSerializer.Serialize(cached) });

        var sut = new FeesService(feesRepo.Object, new Mock<IMastersRepository>().Object, new FakePaymentGateway());
        var res = await sut.CollectCounterPaymentAsync(
            new CollectCounterPaymentRequest
            {
                StudentId = 1,
                Amount = 5000m,
                Mode = "Cash",
                Allocations = [new PaymentAllocationItem { DemandId = 10, Amount = 5000m }]
            },
            "KEY-1", 1, "ACC", "acc.neha", null, TestContext.Current.CancellationToken);

        Assert.Equal("RCP-2627-000042", res.ReceiptNo);
        feesRepo.Verify(r => r.InsertPaymentAsync(It.IsAny<int?>(), It.IsAny<int?>(), It.IsAny<decimal>(), It.IsAny<string>(),
            It.IsAny<string?>(), It.IsAny<string?>(), It.IsAny<string?>(), It.IsAny<IEnumerable<PaymentAllocationItem>?>(),
            It.IsAny<int?>(), It.IsAny<string>(), It.IsAny<string>(), It.IsAny<Guid?>(), It.IsAny<CancellationToken>()), Times.Never);
    }

    [Fact]
    public async Task ExportTally_ReExportWithoutReason_Throws400()
    {
        var sut = new FeesService(new Mock<IFeesRepository>().Object, new Mock<IMastersRepository>().Object, new FakePaymentGateway());

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.ExportTallyXmlAsync(new TallyExportRequest { IsReExport = true, ReExportReason = "  " }, 1, "ACC", "acc.neha", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("REEXPORT_REASON_REQUIRED", ex.Code);
    }

    [Fact]
    public async Task SaveMarksBulk_ExceedingMaxMarks_Throws400()
    {
        var sut = new ExamsService(new Mock<IExamsRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SaveMarksBulkAsync(new MarksSaveBulkRequest
            {
                ExamId = 1,
                CourseId = 1,
                ExamTypeId = 1,
                MaxMarks = 100m,
                Entries = [new MarkEntryRowRequest { StudentId = 10, MarksObtained = 105m }]
            }, 1, "FAC", "fac.arjun", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("MAX_EXCEEDED", ex.Code);
    }

    [Fact]
    public async Task SaveMarksBulk_AbsentWithPositiveMarks_Throws400()
    {
        var sut = new ExamsService(new Mock<IExamsRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SaveMarksBulkAsync(new MarksSaveBulkRequest
            {
                ExamId = 1,
                CourseId = 1,
                ExamTypeId = 1,
                MaxMarks = 100m,
                Entries = [new MarkEntryRowRequest { StudentId = 10, IsAbsent = true, MarksObtained = 15m }]
            }, 1, "FAC", "fac.arjun", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("ABSENT_NONZERO_MARKS", ex.Code);
    }

    [Fact]
    public async Task SubmitProfileUpdate_DisallowedField_Throws400()
    {
        var sut = new PortalService(new Mock<IPortalRepository>().Object);

        var ex = await Assert.ThrowsAsync<DomainException>(() =>
            sut.SubmitProfileUpdateAsync(new SubmitProfileUpdateRequestDto
            {
                StudentId = 1,
                FieldName = "EnrolmentNo",
                NewValue = "HACK-999"
            }, 1, "STU", "stu.ananya", null, TestContext.Current.CancellationToken));

        Assert.Equal(400, ex.StatusCode);
        Assert.Equal("FIELD_NOT_ALLOWED", ex.Code);
    }
}
