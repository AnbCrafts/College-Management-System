<#
.SYNOPSIS
    Generates the complete Postman Collection v2.1 and Local Environment JSON
    for all 199 distinct CMS API endpoints (201 routes across 16 controllers),
    categorized by entity & event with automatic token/ID extraction scripts.
#>
$ErrorActionPreference = 'Stop'

$outDir = $PSScriptRoot
$collectionPath = Join-Path $outDir 'cms.postman_collection.json'
$envPath = Join-Path $outDir 'cms.local.postman_environment.json'

function New-Header {
    param([string]$Key, [string]$Value)
    return [ordered]@{ key = $Key; value = $Value; type = 'text' }
}

function New-Query {
    param([string]$Key, [string]$Value = '', [bool]$Disabled = $false)
    return [ordered]@{ key = $Key; value = $Value; disabled = $Disabled }
}

function New-TestEvent {
    param([string[]]$Lines)
    $ev = [ordered]@{
        listen = 'test'
        script = [ordered]@{
            type = 'text/javascript'
            exec = @($Lines)
        }
    }
    return ,@( $ev )
}

function New-RequestItem {
    param(
        [string]$Name,
        [string]$Method,
        [string]$Path,
        [object]$Body = $null,
        [string]$Description = '',
        [object]$Auth = $null,
        [array]$Headers = @(),
        [array]$Query = @(),
        [string[]]$TestScript = $null,
        [string]$RawBody = $null
    )

    $cleanPath = $Path.TrimStart('/')
    $pathSegments = @($cleanPath -split '/')

    $rawUrl = "{{baseUrl}}/$cleanPath"
    $activeQueries = @($Query | Where-Object { -not $_.disabled })
    if ($activeQueries.Count -gt 0) {
        $qs = ($activeQueries | ForEach-Object { "$($_.key)=$($_.value)" }) -join '&'
        $rawUrl = "$rawUrl?$qs"
    }

    $reqHeaders = New-Object 'System.Collections.Generic.List[object]'
    foreach ($h in $Headers) { $reqHeaders.Add($h) }

    $urlObj = [ordered]@{
        raw  = $rawUrl
        host = @('{{baseUrl}}')
        path = $pathSegments
    }
    if ($Query.Count -gt 0) {
        $urlObj['query'] = $Query
    }

    $reqObj = [ordered]@{
        method = $Method.ToUpperInvariant()
        header = $reqHeaders.ToArray()
        url    = $urlObj
    }

    if ($null -ne $Auth) {
        $reqObj['auth'] = $Auth
    }
    if ($Description) {
        $reqObj['description'] = $Description
    }

    if (-not [string]::IsNullOrEmpty($RawBody)) {
        if (-not ($reqHeaders | Where-Object { $_.key -ieq 'Content-Type' })) {
            $reqHeaders.Add((New-Header 'Content-Type' 'application/json'))
            $reqObj['header'] = $reqHeaders.ToArray()
        }
        $reqObj['body'] = [ordered]@{
            mode    = 'raw'
            raw     = $RawBody
            options = [ordered]@{ raw = [ordered]@{ language = 'json' } }
        }
    }
    elseif ($null -ne $Body) {
        if (-not ($reqHeaders | Where-Object { $_.key -ieq 'Content-Type' })) {
            $reqHeaders.Add((New-Header 'Content-Type' 'application/json'))
            $reqObj['header'] = $reqHeaders.ToArray()
        }
        $json = ConvertTo-Json -InputObject $Body -Depth 12
        $reqObj['body'] = [ordered]@{
            mode    = 'raw'
            raw     = $json
            options = [ordered]@{ raw = [ordered]@{ language = 'json' } }
        }
    }

    $item = [ordered]@{
        name    = $Name
        request = $reqObj
    }
    if ($null -ne $TestScript -and $TestScript.Count -gt 0) {
        $item['event'] = New-TestEvent $TestScript
    }
    return $item
}

function New-Folder {
    param(
        [string]$Name,
        [array]$Items,
        [string]$Description = '',
        [object]$Auth = $null
    )
    $f = [ordered]@{
        name = $Name
        item = $Items
    }
    if ($Description) { $f['description'] = $Description }
    if ($null -ne $Auth) { $f['auth'] = $Auth }
    return $f
}

$NoAuth = [ordered]@{ type = 'noauth' }
$PlatformBearer = [ordered]@{
    type   = 'bearer'
    bearer = @([ordered]@{ key = 'token'; value = '{{platformToken}}'; type = 'string' })
}
$TenantBearer = [ordered]@{
    type   = 'bearer'
    bearer = @([ordered]@{ key = 'token'; value = '{{tenantToken}}'; type = 'string' })
}
$TenantSlugHeader = @( (New-Header 'X-Tenant-Slug' '{{tenantSlug}}') )

$SaveVarFn = @"
function saveVar(key, val) {
  if (val === undefined || val === null) return;
  pm.environment.set(key, String(val));
  pm.collectionVariables.set(key, String(val));
}
"@

# =============================================================================
# FOLDER 01: Health & Diagnostics
# =============================================================================
$f01 = New-Folder -Name '01. Health & Diagnostics' -Auth $NoAuth -Description 'Process liveness & SQL DB readiness probes (anonymous).' -Items @(
    (New-RequestItem -Name 'Health Live (Root)' -Method 'GET' -Path '/health/live'),
    (New-RequestItem -Name 'Health Live (V1 Alias)' -Method 'GET' -Path '/api/v1/health/live'),
    (New-RequestItem -Name 'Health Ready (Root)' -Method 'GET' -Path '/health/ready'),
    (New-RequestItem -Name 'Health Ready (V1 Alias)' -Method 'GET' -Path '/api/v1/health/ready')
)

# =============================================================================
# FOLDER 02: Public SaaS — Plans, Onboarding & Discovery
# =============================================================================
$f02 = New-Folder -Name '02. Public SaaS — Plans, Onboarding & Discovery' -Auth $NoAuth -Description 'Root landing page endpoints (yourcms.com) — no tenant header needed.' -Items @(
    (New-RequestItem -Name 'List Public Subscription Plans' -Method 'GET' -Path '/api/v1/public/plans' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("planId", j.data[0].planId);'
    )),
    (New-RequestItem -Name 'Submit College Onboarding Request' -Method 'POST' -Path '/api/v1/public/onboarding-requests' -Body ([ordered]@{
        collegeName        = 'Demo Tech Institute {{$timestamp}}'
        desiredSlug        = 'demo-{{$timestamp}}'
        desiredCollegeCode = 'DM{{$timestamp}}'
        officialEmail      = 'admin@demo-{{$timestamp}}.edu.in'
        contactName        = 'Dr. A. K. Verma'
        contactPhone       = '9876543210'
        address            = '100 University Avenue, Pune'
        planId             = 2
        billingCycle       = 'Annual'
        paymentReference   = 'UTR{{$timestamp}}'
        paymentProofPath   = $null
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data) {',
        '  saveVar("onboardingRequestId", j.data.onboardingRequestId);',
        '  saveVar("onboardingRequestNo", j.data.requestNo);',
        '}'
    )),
    (New-RequestItem -Name 'Track Onboarding Request by RequestNo' -Method 'GET' -Path '/api/v1/public/onboarding-requests/{{onboardingRequestNo}}' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.rowVersion) saveVar("onboardingRowVersion", j.data.rowVersion);',
        'if (j?.data?.provisionedTenantId) saveVar("provisionedTenantId", j.data.provisionedTenantId);',
        'if (j?.data?.provisionedSlug) saveVar("provisionedTenantSlug", j.data.provisionedSlug);'
    )),
    (New-RequestItem -Name 'Resolve Public Tenant by Slug or Code' -Method 'GET' -Path '/api/v1/public/tenants/resolve' -Query @(
        (New-Query 'slug' '{{tenantSlug}}'),
        (New-Query 'collegeCode' '{{collegeCode}}' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data) saveVar("resolvedTenantId", j.data.tenantId);'
    ))
)

# =============================================================================
# FOLDER 03: Platform SuperAdmin (PSA)
# =============================================================================
$f03 = New-Folder -Name '03. Platform SuperAdmin (PSA)' -Auth $PlatformBearer -Description 'External SuperAdmin UI endpoints (admin.yourcms.com). Requires PSA token; do NOT send X-Tenant-Slug.' -Items @(
    (New-RequestItem -Name 'Platform Admin Login (PSA)' -Method 'POST' -Path '/api/v1/platform/auth/login' -Auth $NoAuth -Body ([ordered]@{
        userName = '{{platformUserName}}'
        password = '{{platformPassword}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.tokens?.accessToken) {',
        '  saveVar("platformToken", j.data.tokens.accessToken);',
        '  pm.test("PSA token captured", () => pm.expect(j.data.user.roleCode).to.eql("PSA"));',
        '}'
    )),
    (New-RequestItem -Name 'Platform Dashboard Overview' -Method 'GET' -Path '/api/v1/platform/dashboard'),
    (New-RequestItem -Name 'List All Subscription Plans' -Method 'GET' -Path '/api/v1/platform/plans'),
    (New-RequestItem -Name 'Create Subscription Plan' -Method 'POST' -Path '/api/v1/platform/plans' -Body ([ordered]@{
        code               = 'PRO{{$timestamp}}'
        name               = 'Pro Campus Plan'
        description        = 'Postman test subscription plan'
        monthlyPriceInr    = 14999.00
        annualPriceInr     = 149990.00
        maxStudents        = 10000
        maxStaff           = 1000
        maxStorageMb       = 51200
        enabledModulesJson = '["ADM","SIS","FAC","TT","ATT","EXM","FEE","LIB","HST","TRN","COM","POR","RPT"]'
        isPublic           = $true
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.planId) {',
        '  saveVar("createdPlanId", j.data.planId);',
        '  saveVar("planRowVersion", j.data.rowVersion);',
        '}'
    )),
    (New-RequestItem -Name 'Update Subscription Plan' -Method 'PUT' -Path '/api/v1/platform/plans/{{createdPlanId}}' -Body ([ordered]@{
        code               = 'PRO_UPD'
        name               = 'Pro Campus Plan (Updated)'
        description        = 'Updated via Postman'
        monthlyPriceInr    = 15999.00
        annualPriceInr     = 159990.00
        maxStudents        = 12000
        maxStaff           = 1200
        maxStorageMb       = 61440
        enabledModulesJson = '["ADM","SIS","FAC","TT","ATT","EXM","FEE","LIB","HST","TRN","COM","POR","RPT"]'
        isPublic           = $true
        rowVersion         = '{{planRowVersion}}'
    })),
    (New-RequestItem -Name 'Delete Subscription Plan' -Method 'DELETE' -Path '/api/v1/platform/plans/{{createdPlanId}}'),
    (New-RequestItem -Name 'List Onboarding Requests (Queue)' -Method 'GET' -Path '/api/v1/platform/onboarding-requests' -Query @(
        (New-Query 'status' 'PendingApproval'),
        (New-Query 'search' '' $true),
        (New-Query 'page' '1'),
        (New-Query 'pageSize' '20')
    )),
    (New-RequestItem -Name 'Get Onboarding Request by ID' -Method 'GET' -Path '/api/v1/platform/onboarding-requests/{{onboardingRequestId}}' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.rowVersion) saveVar("onboardingRowVersion", j.data.rowVersion);'
    )),
    (New-RequestItem -Name 'Approve & Provision College Tenant' -Method 'POST' -Path '/api/v1/platform/onboarding-requests/{{onboardingRequestId}}/approve' -Body ([ordered]@{
        adminUserName     = 'admin.demo'
        adminEmail        = 'admin@demo.edu.in'
        adminTempPassword = 'Temp@Password123'
        reviewRemarks     = 'Approved in Postman verification'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.provisionedTenantId) saveVar("provisionedTenantId", j.data.provisionedTenantId);'
    )),
    (New-RequestItem -Name 'Reject Onboarding Request' -Method 'POST' -Path '/api/v1/platform/onboarding-requests/{{onboardingRequestId}}/reject' -Body ([ordered]@{
        reviewRemarks = 'Payment reference not matched'
    })),
    (New-RequestItem -Name 'List College Tenants & Activity' -Method 'GET' -Path '/api/v1/platform/tenants' -Query @(
        (New-Query 'search' '' $true),
        (New-Query 'status' '' $true),
        (New-Query 'planId' '' $true),
        (New-Query 'page' '1'),
        (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("listedTenantId", j.data.items[0].tenantId);'
    )),
    (New-RequestItem -Name 'Update Tenant Status / Plan / Expiry' -Method 'PATCH' -Path '/api/v1/platform/tenants/{{provisionedTenantId}}' -Body ([ordered]@{
        newStatus          = 'Active'
        newPlanId          = $null
        subscriptionEndsOn = $null
        reason             = 'Verified and activated via Postman'
    }))
)

# =============================================================================
# FOLDER 04: Auth & Session Lifecycle
# =============================================================================
$f04 = New-Folder -Name '04. Auth & Session Lifecycle' -Description 'Tenant authentication, 2FA OTP, token refresh, passwords & session audit.' -Items @(
    (New-RequestItem -Name 'Login (Tenant User)' -Method 'POST' -Path '/api/v1/auth/login' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        userName    = '{{tenantUserName}}'
        password    = '{{tenantPassword}}'
        collegeCode = '{{collegeCode}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.requiresTwoFactor) {',
        '  saveVar("challengeToken", j.data.challengeToken);',
        '  if (j.data.devOtpPreview) saveVar("devOtp", j.data.devOtpPreview);',
        '}',
        'if (j?.data?.tokens?.accessToken) {',
        '  saveVar("tenantToken", j.data.tokens.accessToken);',
        '  saveVar("tenantRefreshToken", j.data.tokens.refreshToken);',
        '}',
        'if (j?.data?.user?.userId) saveVar("userId", j.data.user.userId);'
    )),
    (New-RequestItem -Name 'Verify 2FA OTP' -Method 'POST' -Path '/api/v1/auth/verify-otp' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        challengeToken = '{{challengeToken}}'
        otp            = '{{devOtp}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.tokens?.accessToken) {',
        '  saveVar("tenantToken", j.data.tokens.accessToken);',
        '  saveVar("tenantRefreshToken", j.data.tokens.refreshToken);',
        '}',
        'if (j?.data?.user?.userId) saveVar("userId", j.data.user.userId);'
    )),
    (New-RequestItem -Name 'Resend 2FA OTP' -Method 'POST' -Path '/api/v1/auth/resend-otp' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        challengeToken = '{{challengeToken}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.challengeToken) saveVar("challengeToken", j.data.challengeToken);',
        'if (j?.data?.devOtpPreview) saveVar("devOtp", j.data.devOtpPreview);'
    )),
    (New-RequestItem -Name 'Refresh Access Token' -Method 'POST' -Path '/api/v1/auth/refresh-token' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        refreshToken = '{{tenantRefreshToken}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.accessToken) {',
        '  saveVar("tenantToken", j.data.accessToken);',
        '  saveVar("tenantRefreshToken", j.data.refreshToken);',
        '}'
    )),
    (New-RequestItem -Name 'Get Current User Profile (/auth/me)' -Method 'GET' -Path '/api/v1/auth/me'),
    (New-RequestItem -Name 'Forgot Password' -Method 'POST' -Path '/api/v1/auth/forgot-password' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        emailOrUserName = '{{tenantUserName}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.devToken) saveVar("devResetToken", j.data.devToken);'
    )),
    (New-RequestItem -Name 'Reset Password' -Method 'POST' -Path '/api/v1/auth/reset-password' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        token       = '{{devResetToken}}'
        newPassword = 'NewStrong@Password1'
    })),
    (New-RequestItem -Name 'Change Own Password' -Method 'POST' -Path '/api/v1/auth/change-password' -Body ([ordered]@{
        currentPassword = '{{tenantPassword}}'
        newPassword     = 'Cms@12345'
    })),
    (New-RequestItem -Name 'List User Active Sessions' -Method 'GET' -Path '/api/v1/users/{{userId}}/sessions' -Query @(
        (New-Query 'page' '1'),
        (New-Query 'pageSize' '20')
    )),
    (New-RequestItem -Name 'List User Login History' -Method 'GET' -Path '/api/v1/users/{{userId}}/login-history' -Query @(
        (New-Query 'page' '1'),
        (New-Query 'pageSize' '20')
    )),
    (New-RequestItem -Name 'Logout' -Method 'POST' -Path '/api/v1/auth/logout' -Body ([ordered]@{
        refreshToken = '{{tenantRefreshToken}}'
        allDevices   = $false
    }))
)

# =============================================================================
# FOLDER 05: Users & RBAC Roles
# =============================================================================
$f05 = New-Folder -Name '05. Users & RBAC Roles' -Description 'College Super Admin (SA) user CRUD & Role-Permission matrix.' -Items @(
    (New-RequestItem -Name 'Search Users (SA)' -Method 'GET' -Path '/api/v1/users' -Query @(
        (New-Query 'page' '1'),
        (New-Query 'pageSize' '20'),
        (New-Query 'search' '' $true),
        (New-Query 'roleId' '' $true),
        (New-Query 'isActive' '' $true),
        (New-Query 'isLocked' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("managedUserRowVersion", j.data.items[0].rowVersion);'
    )),
    (New-RequestItem -Name 'Create User (SA)' -Method 'POST' -Path '/api/v1/users' -Body ([ordered]@{
        userName          = 'postman.user.{{$timestamp}}'
        email             = 'postman.{{$timestamp}}@cms.edu.in'
        temporaryPassword = 'Temp@Password123'
        twoFactorEnabled  = $false
        linkedEntityType  = $null
        linkedEntityId    = $null
        roleIds           = @(5)
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.userId) saveVar("managedUserId", j.data.userId);'
    )),
    (New-RequestItem -Name 'Update User (SA)' -Method 'PUT' -Path '/api/v1/users/{{managedUserId}}' -Body ([ordered]@{
        userName         = 'postman.user.updated'
        email            = 'postman.updated@cms.edu.in'
        twoFactorEnabled = $false
        linkedEntityType = $null
        linkedEntityId   = $null
        roleIds          = @(5)
    })),
    (New-RequestItem -Name 'Admin Action on User (Activate/Deactivate/Unlock/ForceReset)' -Method 'PATCH' -Path '/api/v1/users/{{managedUserId}}/action' -Body ([ordered]@{
        action               = 'ForceReset'
        newTemporaryPassword = 'Reset@Password123'
    })),
    (New-RequestItem -Name 'Get Role-Permission Matrix (SA)' -Method 'GET' -Path '/api/v1/roles' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.roles?.length) saveVar("roleId", j.data.roles[0].roleId);'
    )),
    (New-RequestItem -Name 'Update Role Permissions (SA)' -Method 'PUT' -Path '/api/v1/roles/{{roleId}}/permissions' -Body ([ordered]@{
        permissionIds = @(1, 2, 3)
    }))
)

# =============================================================================
# FOLDER 06: Academic Masters & Institution Profile
# =============================================================================
$f06 = New-Folder -Name '06. Academic Masters & Institution Profile' -Description 'Years, Departments, Programs, Courses, Sections, Batches, Grade Schemes & Branding.' -Items @(
    (New-RequestItem -Name 'List Academic Years (Public/Tenant)' -Method 'GET' -Path '/api/v1/masters/academic-years' -Auth $NoAuth -Headers $TenantSlugHeader -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("academicYearId", j.data.items[0].academicYearId);'
    )),
    (New-RequestItem -Name 'Create Academic Year' -Method 'POST' -Path '/api/v1/masters/academic-years' -Body ([ordered]@{
        name      = '2027-28-{{$timestamp}}'
        startDate = '2027-07-01T00:00:00Z'
        endDate   = '2028-06-30T00:00:00Z'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.academicYearId) saveVar("createdAcademicYearId", j.data.academicYearId);'
    )),
    (New-RequestItem -Name 'Update Academic Year' -Method 'PUT' -Path '/api/v1/masters/academic-years/{{createdAcademicYearId}}' -Body ([ordered]@{
        name      = '2027-28-Updated'
        startDate = '2027-07-01T00:00:00Z'
        endDate   = '2028-06-30T00:00:00Z'
    })),
    (New-RequestItem -Name 'Activate Academic Year' -Method 'PATCH' -Path '/api/v1/masters/academic-years/{{academicYearId}}/activate'),
    (New-RequestItem -Name 'List Departments' -Method 'GET' -Path '/api/v1/masters/departments' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("departmentId", j.data.items[0].departmentId);'
    )),
    (New-RequestItem -Name 'Create Department' -Method 'POST' -Path '/api/v1/masters/departments' -Body ([ordered]@{
        code          = 'AI{{$timestamp}}'
        name          = 'Artificial Intelligence'
        hodEmployeeId = $null
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.departmentId) saveVar("createdDepartmentId", j.data.departmentId);'
    )),
    (New-RequestItem -Name 'Update Department' -Method 'PUT' -Path '/api/v1/masters/departments/{{createdDepartmentId}}' -Body ([ordered]@{
        code          = 'AIML'
        name          = 'AI & Machine Learning'
        hodEmployeeId = $null
    })),
    (New-RequestItem -Name 'Delete Department' -Method 'DELETE' -Path '/api/v1/masters/departments/{{createdDepartmentId}}'),
    (New-RequestItem -Name 'List Programs (Public/Tenant)' -Method 'GET' -Path '/api/v1/masters/programs' -Auth $NoAuth -Headers $TenantSlugHeader -Query @(
        (New-Query 'departmentId' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("programId", j.data.items[0].programId);'
    )),
    (New-RequestItem -Name 'Create Program' -Method 'POST' -Path '/api/v1/masters/programs' -Body ([ordered]@{
        departmentId      = '{{departmentId}}'
        code              = 'BTAI{{$timestamp}}'
        name              = 'B.Tech AI'
        level             = 'UG'
        durationSemesters = 8
        gradeSchemeId     = '{{gradeSchemeId}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.programId) saveVar("createdProgramId", j.data.programId);'
    )),
    (New-RequestItem -Name 'List Courses' -Method 'GET' -Path '/api/v1/masters/courses' -Query @(
        (New-Query 'programId' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("courseId", j.data.items[0].courseId);'
    )),
    (New-RequestItem -Name 'Create Course' -Method 'POST' -Path '/api/v1/masters/courses' -Body ([ordered]@{
        programId        = '{{programId}}'
        semesterNo       = 1
        code             = 'CS{{$timestamp}}'
        name             = 'Algorithms & Data Structures'
        credits          = 4
        courseType       = 'Theory'
        maxInternalMarks = 30
        maxExternalMarks = 70
        passMarksPercent = 40
        isElective       = $false
    })),
    (New-RequestItem -Name 'List Sections' -Method 'GET' -Path '/api/v1/masters/sections' -Query @(
        (New-Query 'programId' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("sectionId", j.data.items[0].sectionId);'
    )),
    (New-RequestItem -Name 'List Batches' -Method 'GET' -Path '/api/v1/masters/batches' -Query @(
        (New-Query 'programId' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("batchId", j.data.items[0].batchId);'
    )),
    (New-RequestItem -Name 'List Grade Schemes' -Method 'GET' -Path '/api/v1/masters/grade-schemes' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("gradeSchemeId", j.data[0].gradeSchemeId);'
    )),
    (New-RequestItem -Name 'Get Institution Profile (Public/Tenant)' -Method 'GET' -Path '/api/v1/institution-profile' -Auth $NoAuth -Headers $TenantSlugHeader -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.rowVersion) saveVar("institutionRowVersion", j.data.rowVersion);'
    )),
    (New-RequestItem -Name 'Update Institution Profile (SA)' -Method 'PUT' -Path '/api/v1/institution-profile' -Body ([ordered]@{
        name            = 'AnbCrafts Institute of Technology'
        address         = 'Tech Park Campus, Pune'
        logoPath        = '/uploads/logo.png'
        email           = 'info@anbcrafts.edu.in'
        phone           = '020-25551234'
        website         = 'https://anbcrafts.edu.in'
        primaryColorHex = '#3730A3'
        settings        = '{}'
        rowVersion      = '{{institutionRowVersion}}'
    }))
)

# =============================================================================
# FOLDER 07: Admissions & Merit Lists
# =============================================================================
$f07 = New-Folder -Name '07. Admissions & Merit Lists' -Description 'Public apply/pay/track + Backoffice scrutiny, Merit lists & Admission confirmation.' -Items @(
    (New-RequestItem -Name 'Submit Public Application' -Method 'POST' -Path '/api/v1/admissions/applications' -Auth $NoAuth -Headers $TenantSlugHeader -Body ([ordered]@{
        academicYearId       = 1
        programId            = 1
        firstName            = 'Riya'
        lastName             = 'Verma'
        dob                  = '2007-05-14T00:00:00Z'
        gender               = 'Female'
        email                = 'riya.{{$timestamp}}@example.com'
        mobile               = '9820012345'
        category             = 'General'
        guardianName         = 'Suresh Verma'
        guardianMobile       = '9820012340'
        address              = '12 MG Road, Pune'
        previousMarksPercent = 91.50
        entranceScore        = 88.00
        dpdpConsentGiven     = $true
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data) {',
        '  saveVar("applicationId", j.data.applicationId);',
        '  saveVar("applicationNo", j.data.applicationNo);',
        '}'
    )),
    (New-RequestItem -Name 'Pay Public Application Fee' -Method 'POST' -Path '/api/v1/admissions/applications/{{applicationId}}/payment' -Auth $NoAuth -Headers $TenantSlugHeader),
    (New-RequestItem -Name 'Track Public Application' -Method 'GET' -Path '/api/v1/admissions/track' -Auth $NoAuth -Headers $TenantSlugHeader -Query @(
        (New-Query 'applicationNo' '{{applicationNo}}'),
        (New-Query 'dob' '2007-05-14')
    )),
    (New-RequestItem -Name 'Search Applications (Office)' -Method 'GET' -Path '/api/v1/admissions/applications' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20'), (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'Get Application Detail' -Method 'GET' -Path '/api/v1/admissions/applications/{{applicationId}}' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.application?.rowVersion) saveVar("applicationRowVersion", j.data.application.rowVersion);'
    )),
    (New-RequestItem -Name 'Transition Application Status' -Method 'PATCH' -Path '/api/v1/admissions/applications/{{applicationId}}/status' -Body ([ordered]@{
        toStatus = 'Verified'
        remarks  = 'Documents verified in Postman'
    })),
    (New-RequestItem -Name 'Generate Merit List' -Method 'POST' -Path '/api/v1/admissions/merit-lists/generate' -Body ([ordered]@{
        programId      = 1
        academicYearId = 1
        marksWeight    = 0.70
        entranceWeight = 0.30
        status         = 'Published'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.meritListId) saveVar("meritListId", j.data.meritListId);'
    )),
    (New-RequestItem -Name 'List Merit Lists' -Method 'GET' -Path '/api/v1/admissions/merit-lists' -Query @(
        (New-Query 'programId' '' $true), (New-Query 'academicYearId' '' $true)
    )),
    (New-RequestItem -Name 'Get Merit List Detail' -Method 'GET' -Path '/api/v1/admissions/merit-lists/{{meritListId}}'),
    (New-RequestItem -Name 'Confirm Admission -> Student' -Method 'POST' -Path '/api/v1/admissions/applications/{{applicationId}}/confirm' -Body ([ordered]@{
        batchId           = 1
        sectionId         = 1
        temporaryPassword = 'Temp@Password123'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.studentId) saveVar("studentId", j.data.studentId);'
    ))
)

# =============================================================================
# FOLDER 08: Students & Promotions
# =============================================================================
$f08 = New-Folder -Name '08. Students & Promotions' -Description 'Student directory, 360° profile, promotions & lifecycle status.' -Items @(
    (New-RequestItem -Name 'Search Students' -Method 'GET' -Path '/api/v1/students' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20'),
        (New-Query 'programId' '' $true), (New-Query 'batchId' '' $true), (New-Query 'sectionId' '' $true), (New-Query 'status' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("studentId", j.data.items[0].studentId);'
    )),
    (New-RequestItem -Name 'Get Student 360 Profile' -Method 'GET' -Path '/api/v1/students/{{studentId}}'),
    (New-RequestItem -Name 'Preview / Execute Promotions' -Method 'POST' -Path '/api/v1/students/promotions' -Body ([ordered]@{
        fromYearId         = 1
        toYearId           = 1
        toSemesterNo       = 2
        toSectionId        = 1
        outcome            = 'Promoted'
        maxAllowedBacklogs = 4
        requireClearDues   = $false
        previewOnly        = $true
        remarks            = 'Postman preview run'
        studentIds         = @(1)
    })),
    (New-RequestItem -Name 'Update Student Status' -Method 'PATCH' -Path '/api/v1/students/{{studentId}}/status' -Body ([ordered]@{
        status  = 'Active'
        remarks = 'Verified active in Postman'
    }))
)

# =============================================================================
# FOLDER 09: Faculty, Subject Allocations & Leaves
# =============================================================================
$f09 = New-Folder -Name '09. Faculty, Allocations & Leaves' -Description 'Employees, course-section workload allocations & leave approvals.' -Items @(
    (New-RequestItem -Name 'List Employees' -Method 'GET' -Path '/api/v1/faculty/employees' -Query @(
        (New-Query 'departmentId' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("employeeId", j.data.items[0].employeeId);'
    )),
    (New-RequestItem -Name 'Create Employee' -Method 'POST' -Path '/api/v1/faculty/employees' -Body ([ordered]@{
        employeeCode    = 'EMP{{$timestamp}}'
        firstName       = 'Meera'
        lastName        = 'Nair'
        email           = 'meera.{{$timestamp}}@cms.edu.in'
        mobile          = '9811122233'
        dob             = '1988-03-10T00:00:00Z'
        gender          = 'Female'
        departmentId    = 1
        designation     = 'Assistant Professor'
        joiningDate     = '2026-07-01T00:00:00Z'
        experienceYears = 5
        employeeType    = 'Teaching'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.employeeId) saveVar("createdEmployeeId", j.data.employeeId);'
    )),
    (New-RequestItem -Name 'List Subject Allocations' -Method 'GET' -Path '/api/v1/faculty/allocations' -Query @(
        (New-Query 'academicYearId' '1'), (New-Query 'departmentId' '' $true)
    )),
    (New-RequestItem -Name 'Assign Subject Allocation' -Method 'POST' -Path '/api/v1/faculty/allocations' -Body ([ordered]@{
        academicYearId = 1
        employeeId     = '{{employeeId}}'
        courseId       = '{{courseId}}'
        sectionId      = '{{sectionId}}'
        weeklyHours    = 4
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.allocationId) saveVar("allocationId", j.data.allocationId);'
    )),
    (New-RequestItem -Name 'Delete Subject Allocation' -Method 'DELETE' -Path '/api/v1/faculty/allocations/{{allocationId}}'),
    (New-RequestItem -Name 'List Leave Types' -Method 'GET' -Path '/api/v1/faculty/leave-types' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("leaveTypeId", j.data[0].leaveTypeId);'
    )),
    (New-RequestItem -Name 'List Faculty Leaves' -Method 'GET' -Path '/api/v1/faculty/leaves' -Query @(
        (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'Apply Faculty Leave' -Method 'POST' -Path '/api/v1/faculty/leaves' -Body ([ordered]@{
        employeeId  = '{{employeeId}}'
        leaveTypeId = '{{leaveTypeId}}'
        fromDate    = '2026-12-20T00:00:00Z'
        toDate      = '2026-12-21T00:00:00Z'
        days        = 2
        reason      = 'Conference travel'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.leaveId) saveVar("leaveId", j.data.leaveId);'
    )),
    (New-RequestItem -Name 'Decide Faculty Leave' -Method 'PATCH' -Path '/api/v1/faculty/leaves/{{leaveId}}/decision' -Body ([ordered]@{
        decision = 'Approved'
        remarks  = 'Approved by HOD/MG'
    }))
)

# =============================================================================
# FOLDER 10: Timetable, Periods & Rooms
# =============================================================================
$f10 = New-Folder -Name '10. Timetable, Periods & Rooms' -Description 'Bell periods, rooms & clash-checked weekly timetable slots.' -Items @(
    (New-RequestItem -Name 'List Periods' -Method 'GET' -Path '/api/v1/timetable/periods' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("periodId", j.data[0].periodId);'
    )),
    (New-RequestItem -Name 'List Rooms' -Method 'GET' -Path '/api/v1/timetable/rooms' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("roomId", j.data[0].roomId);'
    )),
    (New-RequestItem -Name 'Get Timetable Grid' -Method 'GET' -Path '/api/v1/timetable' -Query @(
        (New-Query 'academicYearId' '1'),
        (New-Query 'sectionId' '' $true),
        (New-Query 'employeeId' '' $true),
        (New-Query 'roomId' '' $true)
    )),
    (New-RequestItem -Name 'Upsert Timetable Slot' -Method 'POST' -Path '/api/v1/timetable' -Body ([ordered]@{
        academicYearId = 1
        sectionId      = '{{sectionId}}'
        dayOfWeek      = 5
        periodId       = '{{periodId}}'
        courseId       = '{{courseId}}'
        employeeId     = '{{employeeId}}'
        roomId         = '{{roomId}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.entryId) saveVar("timetableEntryId", j.data.entryId);'
    )),
    (New-RequestItem -Name 'Delete Timetable Slot' -Method 'DELETE' -Path '/api/v1/timetable/{{timetableEntryId}}')
)

# =============================================================================
# FOLDER 11: Attendance & Edit Requests
# =============================================================================
$f11 = New-Folder -Name '11. Attendance & Edit Requests' -Description 'Bulk period marking, shortage reports & late-edit approvals.' -Items @(
    (New-RequestItem -Name 'Save Bulk Attendance Session' -Method 'POST' -Path '/api/v1/attendance/sessions' -Body ([ordered]@{
        academicYearId   = 1
        sectionId        = 1
        courseId         = 1
        employeeId       = 1
        periodId         = 1
        sessionDate      = '2026-12-04T00:00:00Z'
        timetableEntryId = $null
        thresholdPercent = 75.00
        details          = @(
            [ordered]@{ studentId = 1; status = 'P'; remarks = $null }
        )
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.sessionId) saveVar("attendanceSessionId", j.data.sessionId);'
    )),
    (New-RequestItem -Name 'Get Attendance Shortage Report' -Method 'GET' -Path '/api/v1/attendance/shortage' -Query @(
        (New-Query 'sectionId' '1'),
        (New-Query 'courseId' '' $true),
        (New-Query 'threshold' '75.00')
    )),
    (New-RequestItem -Name 'List Attendance Edit Requests' -Method 'GET' -Path '/api/v1/attendance/edit-requests' -Query @(
        (New-Query 'status' 'Pending')
    )),
    (New-RequestItem -Name 'Submit Attendance Edit Request' -Method 'POST' -Path '/api/v1/attendance/edit-requests' -Body ([ordered]@{
        sessionId = '{{attendanceSessionId}}'
        reason    = 'Student attended workshop with OD slip'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.requestId) saveVar("attendanceEditRequestId", j.data.requestId);'
    )),
    (New-RequestItem -Name 'Decide Attendance Edit Request' -Method 'PATCH' -Path '/api/v1/attendance/edit-requests/{{attendanceEditRequestId}}/decision' -Body ([ordered]@{
        decision = 'Approved'
    }))
)

# =============================================================================
# FOLDER 12: Examinations, Hall Tickets, Marks, Results & Revaluations (25 routes)
# =============================================================================
$f12 = New-Folder -Name '12. Exams, Hall Tickets, Marks, Results & Revaluations' -Description 'Complete exam lifecycle from exam types -> schedules -> hall tickets -> marks lock/approve -> publish -> reval.' -Items @(
    (New-RequestItem -Name 'List Exam Types' -Method 'GET' -Path '/api/v1/exams/types' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("examTypeId", j.data[0].examTypeId);'
    )),
    (New-RequestItem -Name 'Upsert Exam Type' -Method 'POST' -Path '/api/v1/exams/types' -Body ([ordered]@{
        name             = 'Quiz-{{$timestamp}}'
        category         = 'Internal'
        weightagePercent = 10
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.examTypeId) saveVar("createdExamTypeId", j.data.examTypeId);'
    )),
    (New-RequestItem -Name 'Delete Exam Type' -Method 'DELETE' -Path '/api/v1/exams/types/{{createdExamTypeId}}'),
    (New-RequestItem -Name 'List Exams' -Method 'GET' -Path '/api/v1/exams' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'programId' '' $true), (New-Query 'semesterNo' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("examId", j.data[0].examId);'
    )),
    (New-RequestItem -Name 'Upsert Exam' -Method 'POST' -Path '/api/v1/exams' -Body ([ordered]@{
        academicYearId = 1
        semesterNo     = 1
        programId      = 1
        name           = 'End Sem Dec {{$timestamp}}'
        status         = 'Draft'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.examId) saveVar("createdExamId", j.data.examId);'
    )),
    (New-RequestItem -Name 'Delete Exam' -Method 'DELETE' -Path '/api/v1/exams/{{createdExamId}}'),
    (New-RequestItem -Name 'List Exam Schedules' -Method 'GET' -Path '/api/v1/exams/{{examId}}/schedules'),
    (New-RequestItem -Name 'Upsert Exam Schedule' -Method 'POST' -Path '/api/v1/exams/{{examId}}/schedules' -Body ([ordered]@{
        courseId              = '{{courseId}}'
        examTypeId            = '{{examTypeId}}'
        examDate              = '2026-12-22T00:00:00Z'
        startTime             = '10:00:00'
        endTime               = '13:00:00'
        maxMarks              = 100
        roomId                = '{{roomId}}'
        invigilatorEmployeeId = '{{employeeId}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.scheduleId) saveVar("scheduleId", j.data.scheduleId);'
    )),
    (New-RequestItem -Name 'Delete Exam Schedule' -Method 'DELETE' -Path '/api/v1/exams/schedules/{{scheduleId}}'),
    (New-RequestItem -Name 'Generate Hall Tickets' -Method 'POST' -Path '/api/v1/exams/{{examId}}/hall-tickets/generate' -Body ([ordered]@{
        programId            = 1
        requireClearDues     = $false
        requireMinAttendance = $false
        minAttendancePercent = 75.00
    })),
    (New-RequestItem -Name 'List Hall Ticket Exceptions' -Method 'GET' -Path '/api/v1/exams/{{examId}}/hall-tickets/exceptions'),
    (New-RequestItem -Name 'Get Student Hall Ticket' -Method 'GET' -Path '/api/v1/exams/{{examId}}/hall-tickets/student' -Query @(
        (New-Query 'studentId' '1')
    )),
    (New-RequestItem -Name 'Get Marks Entry Grid' -Method 'GET' -Path '/api/v1/exams/{{examId}}/marks/grid' -Query @(
        (New-Query 'courseId' '{{courseId}}'),
        (New-Query 'examTypeId' '{{examTypeId}}'),
        (New-Query 'sectionId' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length && j.data[0].markId) saveVar("markId", j.data[0].markId);'
    )),
    (New-RequestItem -Name 'Get Marks Completion Matrix' -Method 'GET' -Path '/api/v1/exams/{{examId}}/marks/status' -Query @(
        (New-Query 'departmentId' '' $true)
    )),
    (New-RequestItem -Name 'Save Marks Bulk' -Method 'POST' -Path '/api/v1/exams/marks' -Body ([ordered]@{
        examId     = '{{examId}}'
        courseId   = '{{courseId}}'
        examTypeId = '{{examTypeId}}'
        maxMarks   = 100
        entries    = @(
            [ordered]@{ studentId = 1; marksObtained = 84; isAbsent = $false; isMalpractice = $false }
        )
    })),
    (New-RequestItem -Name 'Lock Marks (Faculty/COE)' -Method 'POST' -Path '/api/v1/exams/marks/lock' -Body ([ordered]@{
        examId     = '{{examId}}'
        courseId   = '{{courseId}}'
        examTypeId = '{{examTypeId}}'
        sectionId  = $null
    })),
    (New-RequestItem -Name 'Approve Marks (HOD/COE)' -Method 'POST' -Path '/api/v1/exams/marks/approve' -Body ([ordered]@{
        examId     = '{{examId}}'
        courseId   = '{{courseId}}'
        examTypeId = '{{examTypeId}}'
        sectionId  = $null
    })),
    (New-RequestItem -Name 'Unlock Marks for Revision (HOD/COE)' -Method 'POST' -Path '/api/v1/exams/marks/unlock' -Body ([ordered]@{
        examId     = '{{examId}}'
        courseId   = '{{courseId}}'
        examTypeId = '{{examTypeId}}'
        sectionId  = $null
    })),
    (New-RequestItem -Name 'Process Exam Results' -Method 'POST' -Path '/api/v1/exams/{{examId}}/results/process' -Body ([ordered]@{
        programId = 1
        semester  = 1
    })),
    (New-RequestItem -Name 'Publish Exam Results' -Method 'POST' -Path '/api/v1/exams/{{examId}}/results/publish'),
    (New-RequestItem -Name 'Get Student Results' -Method 'GET' -Path '/api/v1/exams/results/student' -Query @(
        (New-Query 'studentId' '1'),
        (New-Query 'examId' '{{examId}}' $true)
    )),
    (New-RequestItem -Name 'Get Exam Analytics' -Method 'GET' -Path '/api/v1/exams/{{examId}}/analytics'),
    (New-RequestItem -Name 'List Revaluations' -Method 'GET' -Path '/api/v1/exams/revaluations' -Query @(
        (New-Query 'examId' '' $true), (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'Submit Revaluation (Student/SA)' -Method 'POST' -Path '/api/v1/exams/revaluations' -Body ([ordered]@{
        markId  = '{{markId}}'
        remarks = 'Requesting re-totalling of Q3'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.revaluationId) saveVar("revaluationId", j.data.revaluationId);'
    )),
    (New-RequestItem -Name 'Decide Revaluation (COE/SA)' -Method 'PATCH' -Path '/api/v1/exams/revaluations/{{revaluationId}}/decision' -Body ([ordered]@{
        decision = 'Approved'
        newMarks = 86
        remarks  = 'Rechecked & updated'
    }))
)

# =============================================================================
# FOLDER 13: Fees, Concessions, Payments, Refunds & Tally (29 routes)
# =============================================================================
$f13 = New-Folder -Name '13. Fees, Concessions, Payments, Refunds & Tally' -Description 'Fee heads, structures, demands, counter & online payments, webhooks, late fees, refunds & Tally.' -Items @(
    (New-RequestItem -Name 'List Fee Heads' -Method 'GET' -Path '/api/v1/fees/heads' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("feeHeadId", j.data.items[0].feeHeadId);'
    )),
    (New-RequestItem -Name 'Upsert Fee Head' -Method 'POST' -Path '/api/v1/fees/heads' -Body ([ordered]@{
        code     = 'LAB{{$timestamp}}'
        name     = 'Laboratory Fee'
        headType = 'Tuition'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.feeHeadId) saveVar("createdFeeHeadId", j.data.feeHeadId);'
    )),
    (New-RequestItem -Name 'List Fee Structures' -Method 'GET' -Path '/api/v1/fees/structures' -Query @(
        (New-Query 'programId' '' $true), (New-Query 'academicYearId' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("feeStructureId", j.data[0].feeStructureId);'
    )),
    (New-RequestItem -Name 'Get Fee Structure Detail' -Method 'GET' -Path '/api/v1/fees/structures/{{feeStructureId}}'),
    (New-RequestItem -Name 'Upsert Fee Structure' -Method 'POST' -Path '/api/v1/fees/structures' -Body ([ordered]@{
        programId      = 1
        academicYearId = 1
        yearNo         = 1
        category       = 'GEN'
        name           = 'B.Tech Sem 1 {{$timestamp}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.feeStructureId) saveVar("createdFeeStructureId", j.data.feeStructureId);'
    )),
    (New-RequestItem -Name 'Upsert Fee Structure Detail Line' -Method 'POST' -Path '/api/v1/fees/structures/details' -Body ([ordered]@{
        feeStructureId = '{{createdFeeStructureId}}'
        feeHeadId      = '{{feeHeadId}}'
        term           = 1
        amount         = 12500.00
        dueDate        = '2026-12-31T00:00:00Z'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.feeStructureDetailId) saveVar("feeStructureDetailId", j.data.feeStructureDetailId);'
    )),
    (New-RequestItem -Name 'Delete Fee Structure Detail Line' -Method 'DELETE' -Path '/api/v1/fees/structures/details/{{feeStructureDetailId}}'),
    (New-RequestItem -Name 'Delete Fee Structure' -Method 'DELETE' -Path '/api/v1/fees/structures/{{createdFeeStructureId}}'),
    (New-RequestItem -Name 'Generate Fee Demands (Bulk)' -Method 'POST' -Path '/api/v1/fees/demands/generate' -Body ([ordered]@{
        academicYearId = 1
        programId      = 1
        term           = 1
    })),
    (New-RequestItem -Name 'Search Fee Demands' -Method 'GET' -Path '/api/v1/fees/demands' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20'),
        (New-Query 'academicYearId' '' $true), (New-Query 'programId' '' $true), (New-Query 'studentId' '' $true), (New-Query 'status' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("demandId", j.data.items[0].demandId);'
    )),
    (New-RequestItem -Name 'Get Student Fee Dues Summary' -Method 'GET' -Path '/api/v1/fees/dues' -Query @(
        (New-Query 'studentId' '1')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'const open = (j?.data?.items || []).find(i => i.balanceDue > 0);',
        'if (open) saveVar("openDemandId", open.demandId);'
    )),
    (New-RequestItem -Name 'List Concessions' -Method 'GET' -Path '/api/v1/fees/concessions' -Query @(
        (New-Query 'studentId' '' $true), (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'Request Concession' -Method 'POST' -Path '/api/v1/fees/concessions' -Body ([ordered]@{
        studentId       = 1
        feeHeadId       = '{{feeHeadId}}'
        academicYearId  = 1
        type            = 'Scholarship'
        amountOrPercent = 1000.00
        isPercent       = $false
        reason          = 'Merit scholarship award'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.concessionId) saveVar("concessionId", j.data.concessionId);'
    )),
    (New-RequestItem -Name 'Decide Concession' -Method 'PATCH' -Path '/api/v1/fees/concessions/{{concessionId}}/decision' -Body ([ordered]@{
        decision = 'Approved'
        remarks  = 'Approved by Management'
    })),
    (New-RequestItem -Name 'Collect Counter Payment' -Method 'POST' -Path '/api/v1/fees/payments/collect' -Headers @(
        (New-Header 'Idempotency-Key' '{{$guid}}')
    ) -Body ([ordered]@{
        studentId   = 1
        amount      = 100.00
        mode        = 'Cash'
        allocations = @(
            [ordered]@{ demandId = '{{openDemandId}}'; amount = 100.00 }
        )
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.paymentId) saveVar("paymentId", j.data.paymentId);'
    )),
    (New-RequestItem -Name 'Initiate Online Payment' -Method 'POST' -Path '/api/v1/fees/payments/online/initiate' -Headers @(
        (New-Header 'Idempotency-Key' '{{$guid}}')
    ) -Body ([ordered]@{
        studentId     = 1
        applicationId = $null
        amount        = 100.00
        returnUrl     = '/Fees/OnlinePayment/Callback'
        customerName  = 'Ananya Sharma'
        customerEmail = 'ananya.s@cms.edu.in'
        customerPhone = '9876543210'
        allocations   = @(
            [ordered]@{ demandId = '{{openDemandId}}'; amount = 100.00 }
        )
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data) {',
        '  saveVar("paymentId", j.data.paymentId);',
        '  saveVar("gatewayOrderId", j.data.gatewayOrderId);',
        '}'
    )),
    (New-RequestItem -Name 'Payment Gateway Webhook' -Method 'POST' -Path '/api/v1/fees/payments/webhook/{{webhookProvider}}' -Auth $NoAuth -Headers @(
        (New-Header 'X-Tenant-Slug' '{{tenantSlug}}'),
        (New-Header 'X-Webhook-Signature' 'DEV_SANDBOX_SIG')
    ) -Body ([ordered]@{
        eventId       = 'evt_{{$timestamp}}'
        orderId       = '{{gatewayOrderId}}'
        transactionId = 'txn_{{$timestamp}}'
        captureStatus = 'Captured'
    })),
    (New-RequestItem -Name 'Search Payments Register' -Method 'GET' -Path '/api/v1/fees/payments' -Query @(
        (New-Query 'page' '1'), (New-Query 'pageSize' '20'),
        (New-Query 'studentId' '' $true), (New-Query 'mode' '' $true), (New-Query 'status' '' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("paymentId", j.data.items[0].paymentId);'
    )),
    (New-RequestItem -Name 'Get Payment Receipt' -Method 'GET' -Path '/api/v1/fees/payments/{{paymentId}}/receipt'),
    (New-RequestItem -Name 'List Late Fee Rules' -Method 'GET' -Path '/api/v1/fees/late-fee-rules' -Query @(
        (New-Query 'academicYearId' '1')
    )),
    (New-RequestItem -Name 'Upsert Late Fee Rule' -Method 'POST' -Path '/api/v1/fees/late-fee-rules' -Body ([ordered]@{
        academicYearId  = 1
        programId       = $null
        feeHeadId       = $null
        graceDays       = 7
        calculationType = 'FixedPerDay'
        rateValue       = 50.00
        maxCapAmount    = 1000.00
        isActive        = $true
    })),
    (New-RequestItem -Name 'Apply Overdue Late Fees' -Method 'POST' -Path '/api/v1/fees/late-fee-rules/apply' -Query @(
        (New-Query 'academicYearId' '1'),
        (New-Query 'asOfDate' '' $true)
    )),
    (New-RequestItem -Name 'List Refunds' -Method 'GET' -Path '/api/v1/fees/refunds' -Query @(
        (New-Query 'studentId' '' $true), (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'Submit Refund Request' -Method 'POST' -Path '/api/v1/fees/refunds' -Body ([ordered]@{
        paymentId = '{{paymentId}}'
        amount    = 50.00
        reason    = 'Duplicate fee adjustment'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.refundId) saveVar("refundId", j.data.refundId);'
    )),
    (New-RequestItem -Name 'Decide Refund Request' -Method 'PATCH' -Path '/api/v1/fees/refunds/{{refundId}}/decision' -Body ([ordered]@{
        decision        = 'Approved'
        gatewayRefundId = 'rfnd_manual_001'
    })),
    (New-RequestItem -Name 'Report: Daily Fee Collection' -Method 'GET' -Path '/api/v1/fees/reports/daily-collection' -Query @(
        (New-Query 'fromDate' '' $true), (New-Query 'toDate' '' $true)
    )),
    (New-RequestItem -Name 'Report: Head-Wise Fee Collection' -Method 'GET' -Path '/api/v1/fees/reports/head-wise' -Query @(
        (New-Query 'fromDate' '' $true), (New-Query 'toDate' '' $true)
    )),
    (New-RequestItem -Name 'Report: Fee Defaulters' -Method 'GET' -Path '/api/v1/fees/reports/defaulters' -Query @(
        (New-Query 'academicYearId' '1'), (New-Query 'overdueOnly' 'true')
    )),
    (New-RequestItem -Name 'Export Tally XML Batch' -Method 'POST' -Path '/api/v1/fees/export/tally' -Body ([ordered]@{
        fromDate       = '2026-01-01T00:00:00Z'
        toDate         = '2026-12-31T00:00:00Z'
        exportType     = 'TallyXml'
        isReExport     = $false
        reExportReason = $null
    }))
)

# =============================================================================
# FOLDER 14: Library (13 endpoints)
# =============================================================================
$f14 = New-Folder -Name '14. Library (OPAC, Catalogue, Circulation, Fines & Reservations)' -Items @(
    (New-RequestItem -Name 'Search OPAC Catalogue' -Method 'GET' -Path '/api/v1/library/opac' -Query @(
        (New-Query 'search' '' $true), (New-Query 'category' '' $true), (New-Query 'availableOnly' 'false'), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.items?.length) saveVar("bookId", j.data.items[0].bookId);'
    )),
    (New-RequestItem -Name 'Get Book Detail & Copies' -Method 'GET' -Path '/api/v1/library/books/{{bookId}}' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'const avail = (j?.data?.copies || []).find(c => c.status === "Available");',
        'if (avail) saveVar("copyId", avail.copyId);',
        'else if (j?.data?.copies?.length) saveVar("copyId", j.data.copies[0].copyId);'
    )),
    (New-RequestItem -Name 'Upsert Book' -Method 'POST' -Path '/api/v1/library/books' -Body ([ordered]@{
        isbn      = '978-0134685991'
        title     = 'Effective Clean Systems {{$timestamp}}'
        author    = 'Joshua Author'
        publisher = 'Tech Press'
        category  = 'Computer Science'
        edition   = '3rd'
        type      = 'Book'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.bookId) saveVar("createdBookId", j.data.bookId);'
    )),
    (New-RequestItem -Name 'Upsert Book Copy' -Method 'POST' -Path '/api/v1/library/copies' -Body ([ordered]@{
        bookId       = '{{createdBookId}}'
        barcode      = 'BC-{{$timestamp}}'
        rackLocation = 'CS-RACK-04'
        copyStatus   = 'Available'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.copyId) saveVar("createdCopyId", j.data.copyId);'
    )),
    (New-RequestItem -Name 'Delete Book' -Method 'DELETE' -Path '/api/v1/library/books/{{createdBookId}}'),
    (New-RequestItem -Name 'List Library Issues' -Method 'GET' -Path '/api/v1/library/issues' -Query @(
        (New-Query 'memberId' '' $true)
    )),
    (New-RequestItem -Name 'Issue Book Copy' -Method 'POST' -Path '/api/v1/library/issues' -Body ([ordered]@{
        copyId   = '{{copyId}}'
        memberId = 1
        dueDate  = '2026-12-20T00:00:00Z'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.issueId) saveVar("issueId", j.data.issueId);'
    )),
    (New-RequestItem -Name 'Renew Issued Book' -Method 'POST' -Path '/api/v1/library/issues/{{issueId}}/renew'),
    (New-RequestItem -Name 'Return Issued Book' -Method 'POST' -Path '/api/v1/library/issues/{{issueId}}/return' -Body ([ordered]@{
        isLost        = $false
        isDamaged     = $false
        dailyFineRate = 5.00
        penaltyAmount = 0.00
    })),
    (New-RequestItem -Name 'List Library Fines' -Method 'GET' -Path '/api/v1/library/fines' -Query @(
        (New-Query 'memberId' '' $true), (New-Query 'status' '' $true)
    )),
    (New-RequestItem -Name 'List Reservations' -Method 'GET' -Path '/api/v1/library/reservations' -Query @(
        (New-Query 'bookId' '' $true), (New-Query 'memberId' '' $true)
    )),
    (New-RequestItem -Name 'Create Reservation' -Method 'POST' -Path '/api/v1/library/reservations' -Body ([ordered]@{
        bookId   = '{{bookId}}'
        memberId = 1
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.reservationId) saveVar("reservationId", j.data.reservationId);'
    )),
    (New-RequestItem -Name 'Cancel Reservation' -Method 'DELETE' -Path '/api/v1/library/reservations/{{reservationId}}')
)

# =============================================================================
# FOLDER 15: Hostels & Mess (9 endpoints)
# =============================================================================
$f15 = New-Folder -Name '15. Hostels & Mess Billing' -Items @(
    (New-RequestItem -Name 'List Hostels' -Method 'GET' -Path '/api/v1/hostels' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("hostelId", j.data[0].hostelId);'
    )),
    (New-RequestItem -Name 'Upsert Hostel' -Method 'POST' -Path '/api/v1/hostels' -Body ([ordered]@{
        name             = 'Tagore Residency {{$timestamp}}'
        gender           = 'Male'
        wardenEmployeeId = '{{employeeId}}'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.hostelId) saveVar("hostelId", j.data.hostelId);'
    )),
    (New-RequestItem -Name 'List Hostel Rooms' -Method 'GET' -Path '/api/v1/hostels/rooms' -Query @(
        (New-Query 'hostelId' '{{hostelId}}' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("hostelRoomId", j.data[0].roomId);'
    )),
    (New-RequestItem -Name 'Upsert Hostel Room' -Method 'POST' -Path '/api/v1/hostels/rooms' -Body ([ordered]@{
        hostelId    = '{{hostelId}}'
        block       = 'A'
        roomNo      = 'A-{{$timestamp}}'
        bedCapacity = 2
        monthlyFee  = 4500.00
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.roomId) saveVar("hostelRoomId", j.data.roomId);'
    )),
    (New-RequestItem -Name 'Get Hostel Occupancy Summary' -Method 'GET' -Path '/api/v1/hostels/occupancy' -Query @(
        (New-Query 'hostelId' '' $true)
    )),
    (New-RequestItem -Name 'List Hostel Allocations' -Method 'GET' -Path '/api/v1/hostels/allocations' -Query @(
        (New-Query 'studentId' '' $true), (New-Query 'hostelId' '' $true), (New-Query 'activeOnly' 'true')
    )),
    (New-RequestItem -Name 'Allocate Hostel Room' -Method 'POST' -Path '/api/v1/hostels/allocations' -Body ([ordered]@{
        studentId      = 1
        roomId         = '{{hostelRoomId}}'
        fromDate       = '2026-12-04T00:00:00Z'
        messCharge     = 2500.00
        academicYearId = 1
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.allocationId) saveVar("hostelAllocationId", j.data.allocationId);'
    )),
    (New-RequestItem -Name 'Vacate Hostel Allocation' -Method 'POST' -Path '/api/v1/hostels/allocations/{{hostelAllocationId}}/vacate' -Query @(
        (New-Query 'vacateDate' '2026-12-31' $true)
    )),
    (New-RequestItem -Name 'Generate Monthly Mess Charges' -Method 'POST' -Path '/api/v1/hostels/mess-charges' -Body ([ordered]@{
        hostelId       = '{{hostelId}}'
        billingMonth   = '2026-12-01T00:00:00Z'
        dueDate        = '2026-12-15T00:00:00Z'
        academicYearId = 1
    }))
)

# =============================================================================
# FOLDER 16: Transport (9 endpoints)
# =============================================================================
$f16 = New-Folder -Name '16. Transport (Routes, Stops, Vehicles & Passes)' -Items @(
    (New-RequestItem -Name 'List Transport Routes' -Method 'GET' -Path '/api/v1/transport/routes' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("routeId", j.data[0].routeId);'
    )),
    (New-RequestItem -Name 'Upsert Transport Route' -Method 'POST' -Path '/api/v1/transport/routes' -Body ([ordered]@{
        name = 'Route-South-{{$timestamp}}'
        fare = 1800.00
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.routeId) saveVar("routeId", j.data.routeId);'
    )),
    (New-RequestItem -Name 'List Transport Stops' -Method 'GET' -Path '/api/v1/transport/stops' -Query @(
        (New-Query 'routeId' '{{routeId}}' $true)
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("stopId", j.data[0].stopId);'
    )),
    (New-RequestItem -Name 'Upsert Transport Stop' -Method 'POST' -Path '/api/v1/transport/stops' -Body ([ordered]@{
        routeId  = '{{routeId}}'
        name     = 'Central Square {{$timestamp}}'
        sequence = 1
        fare     = 1600.00
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.stopId) saveVar("stopId", j.data.stopId);'
    )),
    (New-RequestItem -Name 'List Vehicles' -Method 'GET' -Path '/api/v1/transport/vehicles' -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("vehicleId", j.data[0].vehicleId);'
    )),
    (New-RequestItem -Name 'Upsert Vehicle' -Method 'POST' -Path '/api/v1/transport/vehicles' -Body ([ordered]@{
        regNo        = 'MH12-{{$timestamp}}'
        capacity     = 40
        driverName   = 'Suresh Patil'
        driverMobile = '9890011223'
        routeId      = '{{routeId}}'
    })),
    (New-RequestItem -Name 'List Transport Allocations' -Method 'GET' -Path '/api/v1/transport/allocations' -Query @(
        (New-Query 'routeId' '' $true), (New-Query 'studentId' '' $true), (New-Query 'activeOnly' 'true')
    )),
    (New-RequestItem -Name 'Allocate Transport Pass' -Method 'POST' -Path '/api/v1/transport/allocations' -Body ([ordered]@{
        studentId      = 1
        routeId        = '{{routeId}}'
        stopId         = '{{stopId}}'
        fromDate       = '2026-12-04T00:00:00Z'
        academicYearId = 1
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.transportAllocationId) saveVar("transportAllocationId", j.data.transportAllocationId);'
    )),
    (New-RequestItem -Name 'Vacate Transport Allocation' -Method 'POST' -Path '/api/v1/transport/allocations/{{transportAllocationId}}/vacate' -Query @(
        (New-Query 'vacateDate' '2026-12-31' $true)
    ))
)

# =============================================================================
# FOLDER 17: Communication, Notifications & Grievances (15 endpoints)
# =============================================================================
$f17 = New-Folder -Name '17. Communication, Notifications & Grievances' -Items @(
    (New-RequestItem -Name 'List Notices' -Method 'GET' -Path '/api/v1/communication/notices'),
    (New-RequestItem -Name 'Upsert / Publish Notice' -Method 'POST' -Path '/api/v1/communication/notices' -Body ([ordered]@{
        title    = 'Semester Orientation {{$timestamp}}'
        body     = 'All students gather in Main Auditorium at 10:00 AM.'
        status   = 'Published'
        targets  = @([ordered]@{ targetType = 'All'; targetId = $null })
        channels = @('InApp')
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.noticeId) saveVar("noticeId", j.data.noticeId);'
    )),
    (New-RequestItem -Name 'Delete Notice' -Method 'DELETE' -Path '/api/v1/communication/notices/{{noticeId}}'),
    (New-RequestItem -Name 'List Own Notifications' -Method 'GET' -Path '/api/v1/communication/notifications' -Query @(
        (New-Query 'unreadOnly' 'false')
    ) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.length) saveVar("notificationId", j.data[0].notificationId);'
    )),
    (New-RequestItem -Name 'Mark Notification Read' -Method 'PATCH' -Path '/api/v1/communication/notifications/{{notificationId}}/read'),
    (New-RequestItem -Name 'Mark All Notifications Read' -Method 'POST' -Path '/api/v1/communication/notifications/read-all'),
    (New-RequestItem -Name 'List Message Templates' -Method 'GET' -Path '/api/v1/communication/templates'),
    (New-RequestItem -Name 'Upsert Message Template' -Method 'POST' -Path '/api/v1/communication/templates' -Body ([ordered]@{
        code          = 'FEE_REM_{{$timestamp}}'
        channel       = 'Email'
        subject       = 'Fee Due Reminder'
        body          = 'Dear {{StudentName}}, your balance of INR {{Amount}} is due on {{DueDate}}.'
        dltTemplateId = 'DLT123456'
    })),
    (New-RequestItem -Name 'List Campus Events' -Method 'GET' -Path '/api/v1/communication/events'),
    (New-RequestItem -Name 'Upsert Campus Event' -Method 'POST' -Path '/api/v1/communication/events' -Body ([ordered]@{
        title       = 'Annual Tech Fest {{$timestamp}}'
        description = 'Inter-collegiate technical symposium'
        startOn     = '2026-12-28T09:00:00Z'
        endOn       = '2026-12-28T18:00:00Z'
        audience    = 'All'
    })),
    (New-RequestItem -Name 'List Grievances' -Method 'GET' -Path '/api/v1/communication/grievances' -Query @(
        (New-Query 'status' '' $true), (New-Query 'category' '' $true)
    )),
    (New-RequestItem -Name 'Raise Grievance Ticket' -Method 'POST' -Path '/api/v1/communication/grievances' -Body ([ordered]@{
        studentId   = $null
        category    = 'Academic'
        subject     = 'Lab timetable overlap {{$timestamp}}'
        description = 'Two lab batches appear in Room L2 at same hour.'
        priority    = 'Medium'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.ticketId) saveVar("grievanceId", j.data.ticketId);'
    )),
    (New-RequestItem -Name 'Get Grievance Detail & Comments' -Method 'GET' -Path '/api/v1/communication/grievances/{{grievanceId}}'),
    (New-RequestItem -Name 'Add Grievance Comment' -Method 'POST' -Path '/api/v1/communication/grievances/{{grievanceId}}/comments' -Body ([ordered]@{
        commentText    = 'Checked with timetable coordinator; updating shortly.'
        isInternalNote = $false
    })),
    (New-RequestItem -Name 'Update Grievance Status' -Method 'PATCH' -Path '/api/v1/communication/grievances/{{grievanceId}}/status' -Body ([ordered]@{
        status            = 'Resolved'
        assignedToUserId  = $null
        resolutionRemarks = 'Schedule updated'
    }))
)

# =============================================================================
# FOLDER 18: Student & Parent Portal (7 endpoints)
# =============================================================================
$f18 = New-Folder -Name '18. Student & Parent Portal' -Description 'Wards switcher, student dashboard, downloads hub & profile update approvals.' -Items @(
    (New-RequestItem -Name 'List Linked Wards (STU/PAR)' -Method 'GET' -Path '/api/v1/portal/wards'),
    (New-RequestItem -Name 'Get Portal Dashboard' -Method 'GET' -Path '/api/v1/portal/dashboard' -Query @(
        (New-Query 'studentId' '1')
    )),
    (New-RequestItem -Name 'Get Portal Downloads Hub' -Method 'GET' -Path '/api/v1/portal/downloads' -Query @(
        (New-Query 'studentId' '1')
    )),
    (New-RequestItem -Name 'List Profile Update Requests (By Student)' -Method 'GET' -Path '/api/v1/portal/profile-updates' -Query @(
        (New-Query 'studentId' '1')
    )),
    (New-RequestItem -Name 'Submit Profile Update Request (STU/PAR/SA)' -Method 'POST' -Path '/api/v1/portal/profile-updates' -Body ([ordered]@{
        studentId         = 1
        fieldName         = 'Mobile'
        newValue          = '9876500099'
        supportingDocPath = $null
        reason            = 'Updated personal mobile number'
    }) -TestScript @(
        $SaveVarFn,
        'const j = pm.response.json();',
        'if (j?.data?.requestId) saveVar("profileUpdateRequestId", j.data.requestId);'
    )),
    (New-RequestItem -Name 'List Profile Update Approval Queue (SA/RG)' -Method 'GET' -Path '/api/v1/portal/profile-updates/queue' -Query @(
        (New-Query 'status' 'Pending'), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    )),
    (New-RequestItem -Name 'Decide Profile Update Request (SA/RG)' -Method 'PATCH' -Path '/api/v1/portal/profile-updates/{{profileUpdateRequestId}}/decision' -Body ([ordered]@{
        decision      = 'Approved'
        reviewRemarks = 'Verified ID'
    }))
)

# =============================================================================
# FOLDER 19: Reports, Payroll CSV & Audit Logs (7 endpoints)
# =============================================================================
$f19 = New-Folder -Name '19. Reports, Payroll CSV & Audit Logs' -Items @(
    (New-RequestItem -Name 'Executive Admin Dashboard KPIs' -Method 'GET' -Path '/api/v1/reports/admin-dashboard' -Query @(
        (New-Query 'academicYearId' '' $true)
    )),
    (New-RequestItem -Name 'Report: Student Strength' -Method 'GET' -Path '/api/v1/reports/student-strength' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'departmentId' '' $true), (New-Query 'programId' '' $true)
    )),
    (New-RequestItem -Name 'Report: Attendance Compliance' -Method 'GET' -Path '/api/v1/reports/attendance-compliance' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'departmentId' '' $true), (New-Query 'programId' '' $true)
    )),
    (New-RequestItem -Name 'Report: Exam Performance' -Method 'GET' -Path '/api/v1/reports/exam-performance' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'departmentId' '' $true), (New-Query 'programId' '' $true), (New-Query 'examId' '' $true)
    )),
    (New-RequestItem -Name 'Report: Payroll Export (JSON)' -Method 'GET' -Path '/api/v1/reports/payroll-export' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'departmentId' '' $true), (New-Query 'monthStart' '' $true)
    )),
    (New-RequestItem -Name 'Report: Payroll Export (CSV File Download)' -Method 'GET' -Path '/api/v1/reports/payroll-export/csv' -Query @(
        (New-Query 'academicYearId' '' $true), (New-Query 'departmentId' '' $true), (New-Query 'monthStart' '' $true)
    )),
    (New-RequestItem -Name 'Search Compliance Audit Logs (SA/MG)' -Method 'GET' -Path '/api/v1/audit-logs' -Query @(
        (New-Query 'entity' '' $true), (New-Query 'entityId' '' $true), (New-Query 'userId' '' $true), (New-Query 'action' '' $true),
        (New-Query 'fromDate' '' $true), (New-Query 'toDate' '' $true), (New-Query 'page' '1'), (New-Query 'pageSize' '20')
    ))
)

# =============================================================================
# Assemble Collection & Environment JSON
# =============================================================================
$envVars = @(
    [ordered]@{ key = 'baseUrl'; value = 'http://127.0.0.1:5189'; enabled = $true },
    [ordered]@{ key = 'tenantSlug'; value = 'anbcrafts'; enabled = $true },
    [ordered]@{ key = 'collegeCode'; value = 'ANBCRAFTS'; enabled = $true },
    [ordered]@{ key = 'platformUserName'; value = 'platform.admin'; enabled = $true },
    [ordered]@{ key = 'platformPassword'; value = 'Cms@12345'; enabled = $true; type = 'secret' },
    [ordered]@{ key = 'tenantUserName'; value = 'registrar'; enabled = $true },
    [ordered]@{ key = 'tenantPassword'; value = 'Cms@12345'; enabled = $true; type = 'secret' },
    [ordered]@{ key = 'webhookProvider'; value = 'FakeSandbox'; enabled = $true },
    [ordered]@{ key = 'platformToken'; value = ''; enabled = $true; type = 'secret' },
    [ordered]@{ key = 'tenantToken'; value = ''; enabled = $true; type = 'secret' },
    [ordered]@{ key = 'tenantRefreshToken'; value = ''; enabled = $true; type = 'secret' },
    [ordered]@{ key = 'challengeToken'; value = ''; enabled = $true },
    [ordered]@{ key = 'devOtp'; value = ''; enabled = $true },
    [ordered]@{ key = 'devResetToken'; value = ''; enabled = $true },
    [ordered]@{ key = 'planId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdPlanId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'planRowVersion'; value = ''; enabled = $true },
    [ordered]@{ key = 'onboardingRequestId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'onboardingRequestNo'; value = ''; enabled = $true },
    [ordered]@{ key = 'onboardingRowVersion'; value = ''; enabled = $true },
    [ordered]@{ key = 'provisionedTenantId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'userId'; value = '3'; enabled = $true },
    [ordered]@{ key = 'managedUserId'; value = '3'; enabled = $true },
    [ordered]@{ key = 'roleId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'academicYearId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdAcademicYearId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'departmentId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdDepartmentId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'programId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'courseId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'sectionId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'batchId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'gradeSchemeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'institutionRowVersion'; value = ''; enabled = $true },
    [ordered]@{ key = 'applicationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'applicationNo'; value = ''; enabled = $true },
    [ordered]@{ key = 'meritListId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'studentId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'employeeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'allocationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'leaveTypeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'leaveId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'periodId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'roomId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'timetableEntryId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'attendanceSessionId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'attendanceEditRequestId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'examTypeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdExamTypeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'examId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdExamId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'scheduleId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'markId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'revaluationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'feeHeadId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdFeeHeadId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'feeStructureId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdFeeStructureId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'feeStructureDetailId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'demandId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'openDemandId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'concessionId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'paymentId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'gatewayOrderId'; value = ''; enabled = $true },
    [ordered]@{ key = 'refundId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'bookId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'createdBookId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'copyId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'issueId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'reservationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'hostelId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'hostelRoomId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'hostelAllocationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'routeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'stopId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'vehicleId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'transportAllocationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'noticeId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'notificationId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'grievanceId'; value = '1'; enabled = $true },
    [ordered]@{ key = 'profileUpdateRequestId'; value = '1'; enabled = $true }
)

$collection = [ordered]@{
    info     = [ordered]@{
        _postman_id = '7d4d8b3e-9c2a-4f10-8e0a-1234567890ab'
        name        = 'CMS Multi-Tenant SaaS API (V1 — Complete 201 Routes)'
        description = 'Complete Postman Collection v2.1 for CMS.Api covering Health, Public SaaS Onboarding, Platform SuperAdmin (PSA), and all 14 College Tenant Modules with automated token/ID extraction scripts.'
        schema      = 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json'
    }
    auth     = $TenantBearer
    variable = @($envVars | ForEach-Object { [ordered]@{ key = $_.key; value = $_.value } })
    item     = @($f01, $f02, $f03, $f04, $f05, $f06, $f07, $f08, $f09, $f10, $f11, $f12, $f13, $f14, $f15, $f16, $f17, $f18, $f19)
}

$environment = [ordered]@{
    id                    = 'a3f29c11-4455-4b77-9900-abcdef123456'
    name                  = 'CMS Local Dev (127.0.0.1:5189)'
    values                = $envVars
    _postman_variable_scope = 'environment'
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($collectionPath, ($collection | ConvertTo-Json -Depth 25), $utf8NoBom)
[System.IO.File]::WriteAllText($envPath, ($environment | ConvertTo-Json -Depth 10), $utf8NoBom)

Write-Output "Generated: $collectionPath"
Write-Output "Generated: $envPath"
