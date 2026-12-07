using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using CMS.Business.Abstractions;
using CMS.Business.Modules.Files;
using CMS.DataAccess.Core;
using CMS.Models.Auth;
using CMS.Models.Core;
using CMS.Models.Platform;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace CMS.Tests.Integration;

public sealed class MultiTenantOnboardingAndRlsTests : IClassFixture<CmsApiFactory>, IAsyncLifetime
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
    private readonly CmsApiFactory _factory;
    private readonly List<int> _createdTenantIds = [];
    private readonly List<long> _createdOnboardingIds = [];

    public MultiTenantOnboardingAndRlsTests(CmsApiFactory factory) => _factory = factory;

    public ValueTask InitializeAsync() => ValueTask.CompletedTask;

    public async ValueTask DisposeAsync()
    {
        await _factory.CleanupTenantsAsync(_createdTenantIds, _createdOnboardingIds);
    }

    [Fact]
    public async Task EndToEnd_Onboarding_Rls_Modules_Roles_And_FileSecurity_Workflow()
    {
        using var client = _factory.CreateClient();
        var suffix = Guid.NewGuid().ToString("N")[..6];
        var slug = $"itcollege-{suffix}";
        var code = $"IT{suffix.ToUpperInvariant()}";

        // 1. Fetch public plans -> locate STARTER and GROWTH plan IDs
        var plansResp = await client.GetFromJsonAsync<ApiResponse<List<SubscriptionPlanDto>>>(
            "/api/v1/public/plans", JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(plansResp);
        Assert.True(plansResp.Success);
        var starterPlan = Assert.Single(plansResp.Data!, p => p.Code == "STARTER");
        var growthPlan = Assert.Single(plansResp.Data!, p => p.Code == "GROWTH");
        var enterprisePlan = Assert.Single(plansResp.Data!, p => p.Code == "ENTERPRISE");

        // 2. Submit onboarding request & assert duplicate request rejected (409)
        var onboardReq = new OnboardingSubmitRequest
        {
            CollegeName = $"Integration Test College {suffix}",
            DesiredSlug = slug,
            DesiredCollegeCode = code,
            OfficialEmail = $"principal+{suffix}@itcollege.edu.in",
            ContactName = "Dr. Integration Dean",
            ContactPhone = "9876500123",
            Address = "100 Academic Way, Pune",
            PlanId = starterPlan.PlanId,
            BillingCycle = "Annual",
            PaymentReference = $"IT-PAY-{suffix}"
        };

        var submitHttp = await client.PostAsJsonAsync(
            "/api/v1/public/onboarding-requests", onboardReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Created, submitHttp.StatusCode);

        var submitEnv = await submitHttp.Content.ReadFromJsonAsync<ApiResponse<OnboardingSubmitResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(submitEnv?.Data);
        _createdOnboardingIds.Add(submitEnv.Data.OnboardingRequestId);

        var dupSubmitHttp = await client.PostAsJsonAsync(
            "/api/v1/public/onboarding-requests", onboardReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Conflict, dupSubmitHttp.StatusCode);

        // 3. SuperAdmin approves & provisions tenant with explicit temp credentials
        var psaToken = await _factory.MintPlatformAdminTokenAsync();
        const string tempPassword = "Temp@Pass987";
        const string newPassword = "Strong@Pass987";

        using var approveMsg = new HttpRequestMessage(
            HttpMethod.Post,
            $"/api/v1/platform/onboarding-requests/{submitEnv.Data.OnboardingRequestId}/approve")
        {
            Content = JsonContent.Create(new OnboardingApproveRequest
            {
                AdminUserName = "admin",
                AdminEmail = onboardReq.OfficialEmail,
                AdminTempPassword = tempPassword,
                ReviewRemarks = "Automated integration verification"
            })
        };
        approveMsg.Headers.Authorization = new AuthenticationHeaderValue("Bearer", psaToken);

        var approveHttp = await client.SendAsync(approveMsg, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, approveHttp.StatusCode);

        var approveEnv = await approveHttp.Content.ReadFromJsonAsync<ApiResponse<OnboardingApproveResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(approveEnv?.Data);
        var newTenantId = approveEnv.Data.ProvisionedTenantId;
        Assert.True(newTenantId > 1);
        _createdTenantIds.Add(newTenantId);

        // 4. Newly provisioned College Admin signs in via Slug (AND verifies login via CollegeCode too)
        var loginBySlugHttp = await client.PostAsJsonAsync("/api/v1/auth/login", new LoginRequest
        {
            CollegeCode = slug,
            UserName = "admin",
            Password = tempPassword
        }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, loginBySlugHttp.StatusCode);

        var loginByCodeHttp = await client.PostAsJsonAsync("/api/v1/auth/login", new LoginRequest
        {
            CollegeCode = code,
            UserName = "admin",
            Password = tempPassword
        }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, loginByCodeHttp.StatusCode);

        var loginEnv = await loginByCodeHttp.Content.ReadFromJsonAsync<ApiResponse<AuthLoginResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(loginEnv?.Data?.Tokens);
        Assert.NotNull(loginEnv.Data.User);
        Assert.True(loginEnv.Data.User.MustChangePassword);
        Assert.Equal(newTenantId, loginEnv.Data.User.TenantId);
        Assert.Equal(slug, loginEnv.Data.User.TenantSlug);

        var tenantJwt = loginEnv.Data.Tokens.AccessToken;
        var initialRefreshToken = loginEnv.Data.Tokens.RefreshToken;

        // 5. Verify MustChangePassword flag is cleared after changing temporary password
        Assert.True(loginEnv.Data.User.MustChangePassword);

        using (var chgReq = CreateAuthedRequest(HttpMethod.Post, "/api/v1/auth/change-password", tenantJwt, slug,
            new ChangePasswordRequest { CurrentPassword = tempPassword, NewPassword = newPassword }))
        {
            var chgResp = await client.SendAsync(chgReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, chgResp.StatusCode);
        }

        // Login with rotated password & verify RefreshToken rotation works WITHOUT X-Tenant-Slug header
        var reloginHttp = await client.PostAsJsonAsync("/api/v1/auth/login", new LoginRequest
        {
            CollegeCode = code,
            UserName = "admin",
            Password = newPassword
        }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, reloginHttp.StatusCode);
        var reloginEnv = await reloginHttp.Content.ReadFromJsonAsync<ApiResponse<AuthLoginResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(reloginEnv?.Data?.Tokens);
        Assert.False(reloginEnv.Data.User!.MustChangePassword);

        var refreshHttp = await client.PostAsJsonAsync("/api/v1/auth/refresh-token",
            new RefreshTokenRequest { RefreshToken = reloginEnv.Data.Tokens.RefreshToken },
            TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, refreshHttp.StatusCode);
        var refreshEnv = await refreshHttp.Content.ReadFromJsonAsync<ApiResponse<TokenPairDto>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(refreshEnv?.Data?.AccessToken);
        var activeJwt = refreshEnv.Data.AccessToken;

        // Verify previous refresh token from before password change was invalidated
        var staleRefreshHttp = await client.PostAsJsonAsync("/api/v1/auth/refresh-token",
            new RefreshTokenRequest { RefreshToken = initialRefreshToken },
            TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Unauthorized, staleRefreshHttp.StatusCode);

        // 6. Verify Roles & Permissions baseline seed across all non-SA roles + reject foreign Tenant #1 RoleId
        using var matrixReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/roles", activeJwt, slug);
        var matrixResp = await client.SendAsync(matrixReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, matrixResp.StatusCode);
        var matrixEnv = await matrixResp.Content.ReadFromJsonAsync<ApiResponse<RoleMatrixDto>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(matrixEnv?.Data);
        Assert.Equal(11, matrixEnv.Data.Roles.Count);

        var facRole = Assert.Single(matrixEnv.Data.Roles, r => r.RoleCode == "FAC");
        var libRole = Assert.Single(matrixEnv.Data.Roles, r => r.RoleCode == "LIB");
        Assert.True(matrixEnv.Data.RolePermissionMap.TryGetValue(facRole.RoleId, out var facPerms) && facPerms.Count > 0);
        Assert.True(matrixEnv.Data.RolePermissionMap.TryGetValue(libRole.RoleId, out var libPerms) && libPerms.Count > 0);

        // Attempt to assign foreign Tenant #1 RoleId (RoleId = 1 belongs to Tenant 1)
        using var badRoleUserReq = CreateAuthedRequest(HttpMethod.Post, "/api/v1/users", activeJwt, slug,
            new UserUpsertRequest
            {
                UserName = $"badrole.{suffix}",
                Email = $"badrole+{suffix}@itcollege.edu.in",
                TemporaryPassword = "User@12345",
                RoleIds = [1]
            });
        var badRoleResp = await client.SendAsync(badRoleUserReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.BadRequest, badRoleResp.StatusCode);

        // Valid role from Tenant B succeeds
        using var createFacReq = CreateAuthedRequest(HttpMethod.Post, "/api/v1/users", activeJwt, slug,
            new UserUpsertRequest
            {
                UserName = $"fac.{suffix}",
                Email = $"fac+{suffix}@itcollege.edu.in",
                TemporaryPassword = "User@12345",
                RoleIds = [facRole.RoleId]
            });
        var createFacResp = await client.SendAsync(createFacReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Created, createFacResp.StatusCode);

        // 7. Cross-Tenant RLS verification: Tenant B sees ONLY Tenant B users, and mismatched X-Tenant-Slug is rejected
        using var listUsersReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/users?PageSize=50", activeJwt, slug);
        var listUsersResp = await client.SendAsync(listUsersReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, listUsersResp.StatusCode);
        var listUsersEnv = await listUsersResp.Content.ReadFromJsonAsync<ApiResponse<PagedResult<UserListItemDto>>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.NotNull(listUsersEnv?.Data);
        Assert.DoesNotContain(listUsersEnv.Data.Items, u => u.UserName is "hod.cse" or "stu.demo" or "super.admin");

        using var spoofHeaderReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/users", activeJwt, "academixone");
        var spoofResp = await client.SendAsync(spoofHeaderReq, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Forbidden, spoofResp.StatusCode);

        // 8. Package Module Gate & Live Plan Upgrade + Usage API verification
        using (var blockedLibReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/library/opac", activeJwt, slug))
        {
            var libBlocked = await client.SendAsync(blockedLibReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.Forbidden, libBlocked.StatusCode);
        }

        using (var blockedBioStarterReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/biometric/logs", activeJwt, slug))
        {
            var bioStarterBlocked = await client.SendAsync(blockedBioStarterReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.Forbidden, bioStarterBlocked.StatusCode);
        }

        using (var usageReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/institution-profile/usage", activeJwt, slug))
        {
            var usageResp = await client.SendAsync(usageReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, usageResp.StatusCode);
            var usageEnv = await usageResp.Content.ReadFromJsonAsync<ApiResponse<TenantPlanUsageDto>>(
                JsonOptions, TestContext.Current.CancellationToken);
            Assert.NotNull(usageEnv?.Data);
            Assert.Equal("STARTER", usageEnv.Data.PlanCode);
            Assert.Equal(starterPlan.MaxStudents, usageEnv.Data.MaxStudents);
            Assert.Equal(starterPlan.MaxStorageMb, usageEnv.Data.MaxStorageMb);
        }

        // Upgrade Tenant B from STARTER to GROWTH via SuperAdmin
        using (var upgradeReq = CreateAuthedRequest(HttpMethod.Patch, $"/api/v1/platform/tenants/{newTenantId}", psaToken, null,
            new TenantUpdateStatusRequest { NewPlanId = growthPlan.PlanId, Reason = "Upgrade test" }))
        {
            var upgradeResp = await client.SendAsync(upgradeReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, upgradeResp.StatusCode);
        }

        // Cache invalidated immediately -> LIB module now succeeds, BIO remains Enterprise-only (403)
        using (var allowedLibReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/library/opac", activeJwt, slug))
        {
            var libAllowed = await client.SendAsync(allowedLibReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, libAllowed.StatusCode);
        }

        using (var blockedBioGrowthReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/biometric/logs", activeJwt, slug))
        {
            var bioGrowthBlocked = await client.SendAsync(blockedBioGrowthReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.Forbidden, bioGrowthBlocked.StatusCode);
        }

        // 9. File upload security & usage counter check (valid PNG + EICAR rejection + magic-byte mismatch)
        byte[] minimalPng = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D];
        using (var uploadContent = new MultipartFormDataContent())
        {
            var fileContent = new ByteArrayContent(minimalPng);
            fileContent.Headers.ContentType = new MediaTypeHeaderValue("image/png");
            uploadContent.Add(fileContent, "file", "logo.png");

            using var uploadReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/files/upload?category=general")
            {
                Content = uploadContent
            };
            uploadReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", activeJwt);
            uploadReq.Headers.Add("X-Tenant-Slug", slug);
            var uploadResp = await client.SendAsync(uploadReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.Created, uploadResp.StatusCode);
        }

        using (var usageAfterUpload = CreateAuthedRequest(HttpMethod.Get, "/api/v1/institution-profile/usage", activeJwt, slug))
        {
            var usageResp2 = await client.SendAsync(usageAfterUpload, TestContext.Current.CancellationToken);
            var usageEnv2 = await usageResp2.Content.ReadFromJsonAsync<ApiResponse<TenantPlanUsageDto>>(
                JsonOptions, TestContext.Current.CancellationToken);
            Assert.NotNull(usageEnv2?.Data);
            Assert.Equal("GROWTH", usageEnv2.Data.PlanCode);
            Assert.True(usageEnv2.Data.UsedStorageBytes >= minimalPng.Length);
        }

        // Upgrade Tenant B from GROWTH to ENTERPRISE -> Biometric (BIO) module unlocks immediately
        using (var upgradeEntReq = CreateAuthedRequest(HttpMethod.Patch, $"/api/v1/platform/tenants/{newTenantId}", psaToken, null,
            new TenantUpdateStatusRequest { NewPlanId = enterprisePlan.PlanId, Reason = "Enterprise BIO gate check" }))
        {
            var upgradeEntResp = await client.SendAsync(upgradeEntReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, upgradeEntResp.StatusCode);
        }

        using (var allowedBioReq = CreateAuthedRequest(HttpMethod.Get, "/api/v1/biometric/logs", activeJwt, slug))
        {
            var bioAllowed = await client.SendAsync(allowedBioReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, bioAllowed.StatusCode);
        }

        // Spoofed .pdf header returns 400 magic-byte validation error; EICAR inside valid PDF header triggers 422 malware scanner
        using (var spoofPdfContent = new MultipartFormDataContent())
        {
            spoofPdfContent.Add(new ByteArrayContent("not a real pdf"u8.ToArray()), "file", "spoof.pdf");
            using var spoofPdfReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/files/upload?category=general")
            {
                Content = spoofPdfContent
            };
            spoofPdfReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", activeJwt);
            spoofPdfReq.Headers.Add("X-Tenant-Slug", slug);
            var spoofPdfResp = await client.SendAsync(spoofPdfReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.BadRequest, spoofPdfResp.StatusCode);
        }

        using (var eicarContent = new MultipartFormDataContent())
        {
            var eicarBytes = Encoding.ASCII.GetBytes(
                @"%PDF-1.4
X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*");
            eicarContent.Add(new ByteArrayContent(eicarBytes), "file", "bad.pdf");

            using var eicarReq = new HttpRequestMessage(HttpMethod.Post, "/api/v1/files/upload?category=general")
            {
                Content = eicarContent
            };
            eicarReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", activeJwt);
            eicarReq.Headers.Add("X-Tenant-Slug", slug);
            var eicarResp = await client.SendAsync(eicarReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.UnprocessableEntity, eicarResp.StatusCode);
        }

        // 10. Direct SQL RLS check: setting SESSION_CONTEXT to Tenant B hides Tenant #1 rows completely
        await using (var scope = _factory.Services.CreateAsyncScope())
        {
            var config = scope.ServiceProvider.GetRequiredService<Microsoft.Extensions.Configuration.IConfiguration>();
            await using var sqlConn = await CmsApiFactory.OpenWithFallbackAsync(config, TestContext.Current.CancellationToken);

            await using var cmd = sqlConn.CreateCommand();
            cmd.CommandText = """
                EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
                EXEC sys.sp_set_session_context @key = N'TenantId', @value = @Tid;
                SELECT COUNT(1) FROM CMS.Users WHERE UserName = N'hod.cse' AND isDeleted = 0;
                """;
            cmd.Parameters.AddWithValue("@Tid", newTenantId);
            var tenantBVisible = Convert.ToInt32(await cmd.ExecuteScalarAsync(TestContext.Current.CancellationToken));
            Assert.Equal(0, tenantBVisible);

            cmd.Parameters["@Tid"].Value = 1;
            var tenantAVisible = Convert.ToInt32(await cmd.ExecuteScalarAsync(TestContext.Current.CancellationToken));
            Assert.Equal(1, tenantAVisible);
        }

        // 11. Suspend tenant -> API access blocked with 403
        using (var suspendReq = CreateAuthedRequest(HttpMethod.Patch, $"/api/v1/platform/tenants/{newTenantId}", psaToken, null,
            new TenantUpdateStatusRequest { NewStatus = "Suspended", Reason = "Integration suspension check" }))
        {
            var suspendResp = await client.SendAsync(suspendReq, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.OK, suspendResp.StatusCode);
        }

        using (var suspendedCall = CreateAuthedRequest(HttpMethod.Get, "/api/v1/institution-profile/usage", activeJwt, slug))
        {
            var suspendedResp = await client.SendAsync(suspendedCall, TestContext.Current.CancellationToken);
            Assert.Equal(HttpStatusCode.Forbidden, suspendedResp.StatusCode);
        }
    }

    [Fact]
    public async Task Stripe_Verify_Lookup_Pay_Invoice_And_OneTimeCredentials_Flow()
    {
        using var testFactory = _factory.WithWebHostBuilder(builder =>
        {
            builder.ConfigureServices(services =>
            {
                services.AddScoped<IStripeOnboardingGateway, DeterministicStripeTestGateway>();
            });
        });

        using var client = testFactory.CreateClient();
        var suffix = Guid.NewGuid().ToString("N")[..6];
        var slug = $"stcol-{suffix}";
        var code = $"ST{suffix.ToUpperInvariant()}";
        var collegeName = $"Stripe Test College {suffix}";

        var plansResp = await client.GetFromJsonAsync<ApiResponse<List<SubscriptionPlanDto>>>(
            "/api/v1/public/plans", JsonOptions, TestContext.Current.CancellationToken);
        var growthPlan = Assert.Single(plansResp!.Data!, p => p.Code == "GROWTH");

        // 1. Submit inquiry WITHOUT PaymentReference or file upload
        var submitHttp = await client.PostAsJsonAsync(
            "/api/v1/public/onboarding-requests",
            new OnboardingSubmitRequest
            {
                CollegeName = collegeName,
                DesiredSlug = slug,
                DesiredCollegeCode = code,
                OfficialEmail = $"admin+{suffix}@stripecollege.edu.in",
                ContactName = "Dr. Stripe Dean",
                ContactPhone = "9876543210",
                Address = "200 Gateway Road, Pune",
                PlanId = growthPlan.PlanId,
                BillingCycle = "Monthly"
            },
            TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Created, submitHttp.StatusCode);

        var submitEnv = await submitHttp.Content.ReadFromJsonAsync<ApiResponse<OnboardingSubmitResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        var requestId = submitEnv!.Data!.OnboardingRequestId;
        _createdOnboardingIds.Add(requestId);

        // 2. Track by CollegeName + CollegeCode -> PendingApproval
        var lookupUrl = $"/api/v1/public/onboarding-requests/lookup?collegeName={Uri.EscapeDataString(collegeName)}&collegeCode={Uri.EscapeDataString(code)}";
        var pendingLookup = await client.GetFromJsonAsync<ApiResponse<OnboardingRequestDto>>(
            lookupUrl, JsonOptions, TestContext.Current.CancellationToken);
        Assert.Equal("PendingApproval", pendingLookup!.Data!.Status);

        // 3. SuperAdmin verifies -> transitions to PaymentPending with checkout URL
        var psaToken = await _factory.MintPlatformAdminTokenAsync();
        using var verifyMsg = CreateAuthedRequest(
            HttpMethod.Post,
            $"/api/v1/platform/onboarding-requests/{requestId}/verify",
            psaToken,
            null,
            new OnboardingVerifyRequest { ReviewRemarks = "Verified college registration" });
        var verifyResp = await client.SendAsync(verifyMsg, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, verifyResp.StatusCode);

        var verifyEnv = await verifyResp.Content.ReadFromJsonAsync<ApiResponse<OnboardingVerifyResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.Equal("PaymentPending", verifyEnv!.Data!.Status);
        Assert.False(string.IsNullOrWhiteSpace(verifyEnv.Data.StripeSessionId));
        Assert.Contains(verifyEnv.Data.StripeSessionId, verifyEnv.Data.PaymentCheckoutUrl);

        var verifiedLookup = await client.GetFromJsonAsync<ApiResponse<OnboardingRequestDto>>(
            lookupUrl, JsonOptions, TestContext.Current.CancellationToken);
        Assert.Equal("PaymentPending", verifiedLookup!.Data!.Status);
        Assert.Equal(verifyEnv.Data.PaymentCheckoutUrl, verifiedLookup.Data.PaymentCheckoutUrl);

        // 4. Complete Stripe checkout payment -> provisions tenant + returns invoice & one-time TempPassword
        var completeResp = await client.PostAsJsonAsync(
            "/api/v1/public/onboarding-requests/stripe/complete",
            new OnboardingStripeCompleteRequest { SessionId = verifyEnv.Data.StripeSessionId },
            TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, completeResp.StatusCode);

        var receiptEnv = await completeResp.Content.ReadFromJsonAsync<ApiResponse<OnboardingPaymentReceiptDto>>(
            JsonOptions, TestContext.Current.CancellationToken);
        var receipt = receiptEnv!.Data!;
        Assert.True(receipt.ProvisionedTenantId > 1);
        _createdTenantIds.Add(receipt.ProvisionedTenantId);
        Assert.False(string.IsNullOrWhiteSpace(receipt.InvoiceNo));
        Assert.Equal("admin", receipt.AdminUserName);
        Assert.False(string.IsNullOrWhiteSpace(receipt.TempPassword));
        Assert.False(receipt.AlreadyProvisioned);

        // 5. Repeat call (browser refresh / webhook race) is idempotent and does NOT re-expose TempPassword
        var repeatResp = await client.PostAsJsonAsync(
            "/api/v1/public/onboarding-requests/stripe/complete",
            new OnboardingStripeCompleteRequest { SessionId = verifyEnv.Data.StripeSessionId },
            TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, repeatResp.StatusCode);
        var repeatEnv = await repeatResp.Content.ReadFromJsonAsync<ApiResponse<OnboardingPaymentReceiptDto>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.True(repeatEnv!.Data!.AlreadyProvisioned);
        Assert.Null(repeatEnv.Data.TempPassword);
        Assert.Equal(receipt.ProvisionedTenantId, repeatEnv.Data.ProvisionedTenantId);

        // 6. Newly auto-generated College Admin signs in with popped TempPassword -> MustChangePassword is true
        var loginResp = await client.PostAsJsonAsync("/api/v1/auth/login", new LoginRequest
        {
            CollegeCode = code,
            UserName = receipt.AdminUserName,
            Password = receipt.TempPassword!
        }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, loginResp.StatusCode);

        var loginEnv = await loginResp.Content.ReadFromJsonAsync<ApiResponse<AuthLoginResult>>(
            JsonOptions, TestContext.Current.CancellationToken);
        Assert.True(loginEnv!.Data!.User!.MustChangePassword);
    }

    private sealed class DeterministicStripeTestGateway : IStripeOnboardingGateway
    {
        public bool IsConfigured => false;

        public Task<StripeCheckoutSessionResult> CreateCheckoutSessionAsync(
            long onboardingRequestId, string requestNo, string collegeName, string collegeCode,
            string slug, string officialEmail, string planName, string billingCycle,
            decimal amountInr, string successUrl, string cancelUrl, CancellationToken ct = default)
        {
            var sid = $"cs_sandbox_{onboardingRequestId}_{Guid.NewGuid():N}"[..36];
            var url = successUrl.Replace("{CHECKOUT_SESSION_ID}", Uri.EscapeDataString(sid), StringComparison.Ordinal);
            return Task.FromResult(new StripeCheckoutSessionResult(sid, url, IsSandbox: true));
        }

        public Task<StripeSessionVerificationResult> VerifyCheckoutSessionAsync(string sessionId, CancellationToken ct = default)
        {
            var parts = sessionId.Split('_', StringSplitOptions.RemoveEmptyEntries);
            var reqId = parts.Length >= 3 && long.TryParse(parts[2], out var id) ? id : 0;
            return Task.FromResult(new StripeSessionVerificationResult(reqId > 0, sessionId, $"pi_test_{reqId}", reqId, 0m));
        }

        public bool VerifyWebhookSignature(string rawPayload, string? stripeSignatureHeader) => true;
    }

    private static HttpRequestMessage CreateAuthedRequest(
        HttpMethod method,
        string uri,
        string bearerToken,
        string? tenantSlug,
        object? jsonBody = null)
    {
        var req = new HttpRequestMessage(method, uri);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearerToken);
        if (!string.IsNullOrWhiteSpace(tenantSlug))
            req.Headers.Add("X-Tenant-Slug", tenantSlug);
        if (jsonBody is not null)
            req.Content = JsonContent.Create(jsonBody);
        return req;
    }
}
