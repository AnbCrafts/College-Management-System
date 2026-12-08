using CMS.Api.Extensions;
using CMS.Business.Modules.Auth;
using CMS.Models.Auth;
using CMS.Models.Core;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace CMS.Api.Controllers.V1;

[ApiController]
[Route("api/v1")]
public sealed class AuthController : CmsApiControllerBase
{
    private readonly IAuthService _auth;

    public AuthController(IAuthService auth) => _auth = auth;

    [HttpPost("auth/login")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse<AuthLoginResult>>> Login([FromBody] LoginRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var ip = HttpContext.Connection.RemoteIpAddress?.ToString();
            var ua = Request.Headers.UserAgent.ToString();
            var result = await _auth.LoginAsync(request, ip, ua, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<AuthLoginResult>.Ok(result, result.RequiresTwoFactor ? "OTP verification required." : "Login successful.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/verify-otp")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse<AuthLoginResult>>> VerifyOtp([FromBody] OtpVerifyRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var ip = HttpContext.Connection.RemoteIpAddress?.ToString();
            var result = await _auth.VerifyOtpAsync(request, ip, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<AuthLoginResult>.Ok(result, "OTP verified.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/resend-otp")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse<AuthLoginResult>>> ResendOtp([FromBody] OtpResendRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _auth.ResendOtpAsync(request, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<AuthLoginResult>.Ok(result, "OTP resent.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/refresh-token")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<TokenPairDto>>> Refresh([FromBody] RefreshTokenRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var ip = HttpContext.Connection.RemoteIpAddress?.ToString();
            var pair = await _auth.RefreshAsync(request, ip, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<TokenPairDto>.Ok(pair, "Token refreshed.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/logout")]
    [Authorize]
    public async Task<ActionResult<ApiResponse>> Logout([FromBody] LogoutRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _auth.LogoutAsync(User.GetUserId(), User.GetPrimaryRole(), User.GetUserName(), request, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Logged out.", HttpContext.GetTraceId()));
        });

    [HttpGet("auth/me")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<AuthenticatedUserDto>>> Me(CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var profile = await _auth.GetMeAsync(User.GetUserId(), ct);
            return Ok(ApiResponse<AuthenticatedUserDto>.Ok(profile, "Profile loaded.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/forgot-password")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse<object?>>> ForgotPassword([FromBody] ForgotPasswordRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var devPreview = await _auth.ForgotPasswordAsync(request, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object?>.Ok(devPreview is null ? null : new { devToken = devPreview }, "If the account exists, a password reset link has been sent.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/reset-password")]
    [AllowAnonymous]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<ApiResponse>> ResetPassword([FromBody] ResetPasswordRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _auth.ResetPasswordAsync(request, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Password reset successfully.", HttpContext.GetTraceId()));
        });

    [HttpPost("auth/change-password")]
    [Authorize]
    public async Task<ActionResult<ApiResponse>> ChangePassword([FromBody] ChangePasswordRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _auth.ChangePasswordAsync(User.GetUserId(), User.GetUserName(), request, HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Password changed successfully.", HttpContext.GetTraceId()));
        });

    [HttpGet("users/{id:int}/sessions")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<PagedResult<ActiveSessionDto>>>> Sessions(int id, [FromQuery] int page = 1, [FromQuery] int pageSize = 20, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var result = await _auth.ListSessionsAsync(id, User.GetUserId(), User.GetPrimaryRole(), page, pageSize, ct);
            return Ok(ApiResponse<PagedResult<ActiveSessionDto>>.Ok(result, "Sessions retrieved.", HttpContext.GetTraceId()));
        });

    [HttpGet("users/{id:int}/login-history")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<PagedResult<LoginHistoryItemDto>>>> LoginHistory(int id, [FromQuery] int page = 1, [FromQuery] int pageSize = 20, CancellationToken ct = default) => await ExecuteAsync(async () =>
        {
            var result = await _auth.ListLoginHistoryAsync(id, User.GetUserId(), User.GetPrimaryRole(), page, pageSize, ct);
            return Ok(ApiResponse<PagedResult<LoginHistoryItemDto>>.Ok(result, "Login history retrieved.", HttpContext.GetTraceId()));
        });

    [HttpGet("users")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<PagedResult<UserListItemDto>>>> SearchUsers([FromQuery] UserSearchFilter filter, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var result = await _auth.SearchUsersAsync(filter, ct);
            return Ok(ApiResponse<PagedResult<UserListItemDto>>.Ok(result, "Users retrieved.", HttpContext.GetTraceId()));
        });

    [HttpPost("users")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<object>>> CreateUser([FromBody] UserUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            request.UserId = null;
            var userId = await _auth.UpsertUserAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Created($"/api/v1/users/{userId}", ApiResponse<object>.Ok(new { userId }, "User created.", HttpContext.GetTraceId()));
        });

    [HttpPut("users/{id:int}")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<object>>> UpdateUser(int id, [FromBody] UserUpsertRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            request.UserId = id;
            var userId = await _auth.UpsertUserAsync(request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse<object>.Ok(new { userId }, "User updated.", HttpContext.GetTraceId()));
        });

    [HttpPatch("users/{id:int}/action")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse>> AdminAction(int id, [FromBody] UserAdminActionRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _auth.AdminActionAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok($"Action '{request.Action}' applied.", HttpContext.GetTraceId()));
        });

    [HttpGet("roles")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse<RoleMatrixDto>>> RoleMatrix(CancellationToken ct) => await ExecuteAsync(async () =>
        {
            var matrix = await _auth.GetRolePermissionMatrixAsync(ct);
            return Ok(ApiResponse<RoleMatrixDto>.Ok(matrix, "Role-permission matrix loaded.", HttpContext.GetTraceId()));
        });

    [HttpPut("roles/{id:int}/permissions")]
    [Authorize(Roles = "SA")]
    public async Task<ActionResult<ApiResponse>> UpdateRolePermissions(int id, [FromBody] UpdateRolePermissionsRequest request, CancellationToken ct) => await ExecuteAsync(async () =>
        {
            await _auth.UpdateRolePermissionsAsync(id, request, User.GetUserId(), User.GetUserName(), HttpContext.GetCorrelationId(), ct);
            return Ok(ApiResponse.Ok("Role permissions updated.", HttpContext.GetTraceId()));
        });
}
