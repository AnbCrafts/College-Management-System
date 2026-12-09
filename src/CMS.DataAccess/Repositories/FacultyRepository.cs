using System.Data;
using CMS.DataAccess.Core;
using CMS.Models.Core;
using CMS.Models.Faculty;

namespace CMS.DataAccess.Repositories;

public interface IFacultyRepository
{
    Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default);
    Task<int> CreateEmployeeAsync(EmployeeCreateRequest request, int userId, string actingUserName, Guid? correlationId, string? tempPasswordHash = null, CancellationToken ct = default);
    Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default);
    Task<int> AssignAllocationAsync(SubjectAllocationRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default);
    Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default);
    Task<int> ApplyLeaveAsync(LeaveApplyRequest request, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default);
    Task DecideLeaveAsync(int leaveId, LeaveDecideRequest request, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default);
}

public sealed class FacultyRepository : IFacultyRepository
{
    private readonly SqlHelper _sql;

    public FacultyRepository(SqlHelper sql) => _sql = sql;

    public async Task<PagedResult<EmployeeListItemDto>> ListEmployeesAsync(
        int? departmentId, string? search, PagedRequest paging, int userId, string roleCode, CancellationToken ct = default)
    {
        var items = new List<EmployeeListItemDto>();
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteReaderAsync(
            StoredProcedures.FacEmployeeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@Search", SqlDbType.NVarChar, search),
                SqlHelper.Param("@PageNo", SqlDbType.Int, paging.Page),
                SqlHelper.Param("@PageSize", SqlDbType.Int, paging.PageSize),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                total
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    items.Add(new EmployeeListItemDto
                    {
                        EmployeeId = reader.GetInt32("EmployeeId"),
                        EmployeeCode = reader.GetString("EmployeeCode"),
                        FirstName = reader.GetString("FirstName"),
                        LastName = reader.GetString("LastName"),
                        Email = reader.GetString("Email"),
                        Mobile = reader.GetString("Mobile"),
                        DepartmentId = reader.GetInt32("DepartmentId"),
                        DepartmentCode = reader.GetString("DepartmentCode"),
                        DepartmentName = reader.GetString("DepartmentName"),
                        Designation = reader.GetString("Designation"),
                        JoiningDate = reader.GetDateTime("JoiningDate"),
                        ExperienceYears = reader.GetDecimal("ExperienceYears"),
                        EmployeeType = reader.GetString("EmployeeType"),
                        Status = reader.GetString("Status")
                    });
                }
            },
            ct);

        return new PagedResult<EmployeeListItemDto>
        {
            Items = items,
            Page = paging.Page,
            PageSize = paging.PageSize,
            TotalCount = total.Value is null or DBNull ? 0 : (int)total.Value
        };
    }

    public async Task<int> CreateEmployeeAsync(
        EmployeeCreateRequest req, int userId, string actingUserName, Guid? correlationId, string? tempPasswordHash = null, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@EmployeeId", SqlDbType.Int);
        var total = SqlHelper.OutputParam("@TotalCount", SqlDbType.Int);

        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FacEmployeeManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Create"),
                outId,
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, req.DepartmentId),
                SqlHelper.Param("@EmployeeType", SqlDbType.VarChar, req.EmployeeType),
                SqlHelper.Param("@EmployeeCode", SqlDbType.NVarChar, req.EmployeeCode.Trim().ToUpperInvariant()),
                SqlHelper.Param("@FirstName", SqlDbType.NVarChar, req.FirstName.Trim()),
                SqlHelper.Param("@LastName", SqlDbType.NVarChar, req.LastName.Trim()),
                SqlHelper.Param("@Email", SqlDbType.NVarChar, req.Email.Trim()),
                SqlHelper.Param("@Mobile", SqlDbType.NVarChar, req.Mobile.Trim()),
                SqlHelper.Param("@DOB", SqlDbType.Date, req.DOB.Date),
                SqlHelper.Param("@Gender", SqlDbType.VarChar, req.Gender),
                SqlHelper.Param("@Designation", SqlDbType.NVarChar, req.Designation.Trim()),
                SqlHelper.Param("@JoiningDate", SqlDbType.Date, req.JoiningDate.Date),
                SqlHelper.Param("@ExperienceYears", SqlDbType.Decimal, req.ExperienceYears),
                SqlHelper.Param("@CreatePortalLogin", SqlDbType.Bit, req.CreatePortalLogin),
                SqlHelper.Param("@PortalRoleCode", SqlDbType.VarChar, req.PortalRoleCode),
                SqlHelper.Param("@PortalUserName", SqlDbType.NVarChar, req.PortalUserName),
                SqlHelper.Param("@EmpTempPasswordHash", SqlDbType.NVarChar, tempPasswordHash),
                SqlHelper.Param("@TempPasswordPlain", SqlDbType.NVarChar, req.CreatePortalLogin ? req.TempPassword : null),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, "SA"),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                total
            ],
            ct);

        return (int)outId.Value;
    }

    public async Task<List<SubjectAllocationViewDto>> ListAllocationsAsync(
        int? academicYearId, int? departmentId, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<SubjectAllocationViewDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FacSubjectAllocationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "List"),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, academicYearId),
                SqlHelper.Param("@DepartmentId", SqlDbType.Int, departmentId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new SubjectAllocationViewDto
                    {
                        AllocationId = reader.GetInt32("AllocationId"),
                        AcademicYearId = reader.GetInt32("AcademicYearId"),
                        EmployeeId = reader.GetInt32("EmployeeId"),
                        EmployeeCode = reader.GetString("EmployeeCode"),
                        FacultyName = reader.GetString("FacultyName"),
                        CourseId = reader.GetInt32("CourseId"),
                        CourseCode = reader.GetString("CourseCode"),
                        CourseName = reader.GetString("CourseName"),
                        SectionId = reader.GetInt32("SectionId"),
                        SectionName = reader.GetString("SectionName"),
                        ProgramCode = reader.GetString("ProgramCode"),
                        SemesterNo = reader.GetByte("SemesterNo"),
                        WeeklyHours = reader.GetByte("WeeklyHours")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> AssignAllocationAsync(
        SubjectAllocationRequest req, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@AllocationId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FacSubjectAllocationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Assign"),
                outId,
                SqlHelper.Param("@EmployeeId", SqlDbType.Int, req.EmployeeId),
                SqlHelper.Param("@CourseId", SqlDbType.Int, req.CourseId),
                SqlHelper.Param("@SectionId", SqlDbType.Int, req.SectionId),
                SqlHelper.Param("@AcademicYearId", SqlDbType.Int, req.AcademicYearId),
                SqlHelper.Param("@WeeklyHours", SqlDbType.TinyInt, req.WeeklyHours),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, "SA"),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);
        return (int)outId.Value;
    }

    public Task DeleteAllocationAsync(int allocationId, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FacSubjectAllocationManage,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "Delete"),
                SqlHelper.Param("@AllocationId", SqlDbType.Int, allocationId),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, "SA"),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId)
            ],
            ct);

    public async Task<List<LeaveTypes>> ListLeaveTypesAsync(CancellationToken ct = default)
    {
        var list = new List<LeaveTypes>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FacLeaveQueryAndTypes,
            [SqlHelper.Param("@Action", SqlDbType.VarChar, "ListTypes")],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new LeaveTypes
                    {
                        LeaveTypeId = reader.GetInt32("LeaveTypeId"),
                        Code = reader.GetString("Code"),
                        Name = reader.GetString("Name"),
                        AnnualQuota = reader.GetDecimal("AnnualQuota")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<List<LeaveApplicationViewDto>> ListLeavesAsync(string? status, int userId, string roleCode, CancellationToken ct = default)
    {
        var list = new List<LeaveApplicationViewDto>();
        await _sql.ExecuteReaderAsync(
            StoredProcedures.FacLeaveQueryAndTypes,
            [
                SqlHelper.Param("@Action", SqlDbType.VarChar, "ListApplications"),
                SqlHelper.Param("@Status", SqlDbType.VarChar, status),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode)
            ],
            async (reader, token) =>
            {
                while (await reader.ReadAsync(token))
                {
                    list.Add(new LeaveApplicationViewDto
                    {
                        LeaveId = reader.GetInt32("LeaveId"),
                        EmployeeId = reader.GetInt32("EmployeeId"),
                        EmployeeCode = reader.GetString("EmployeeCode"),
                        EmployeeName = reader.GetString("EmployeeName"),
                        DepartmentCode = reader.GetString("DepartmentCode"),
                        LeaveTypeId = reader.GetInt32("LeaveTypeId"),
                        LeaveTypeCode = reader.GetString("LeaveTypeCode"),
                        LeaveTypeName = reader.GetString("LeaveTypeName"),
                        FromDate = reader.GetDateTime("FromDate"),
                        ToDate = reader.GetDateTime("ToDate"),
                        Days = reader.GetDecimal("Days"),
                        Reason = reader.GetString("Reason"),
                        Status = reader.GetString("Status"),
                        DecisionOn = reader.GetNullableDateTime("DecisionOn")
                    });
                }
            },
            ct);
        return list;
    }

    public async Task<int> ApplyLeaveAsync(
        LeaveApplyRequest req, int userId, string actingUserName, Guid? correlationId, CancellationToken ct = default)
    {
        var outId = SqlHelper.OutputParam("@LeaveId", SqlDbType.Int);
        await _sql.ExecuteNonQueryAsync(
            StoredProcedures.FacLeaveApply,
            [
                SqlHelper.Param("@EmployeeId", SqlDbType.Int, req.EmployeeId),
                SqlHelper.Param("@LeaveTypeId", SqlDbType.Int, req.LeaveTypeId),
                SqlHelper.Param("@FromDate", SqlDbType.Date, req.FromDate.Date),
                SqlHelper.Param("@ToDate", SqlDbType.Date, req.ToDate.Date),
                SqlHelper.Param("@Days", SqlDbType.Decimal, req.Days),
                SqlHelper.Param("@Reason", SqlDbType.NVarChar, req.Reason.Trim()),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                outId
            ],
            ct);
        return (int)outId.Value;
    }

    public Task DecideLeaveAsync(
        int leaveId, LeaveDecideRequest req, int userId, string roleCode, string actingUserName, Guid? correlationId, CancellationToken ct = default) =>
        _sql.ExecuteNonQueryAsync(
            StoredProcedures.FacLeaveDecide,
            [
                SqlHelper.Param("@LeaveId", SqlDbType.Int, leaveId),
                SqlHelper.Param("@Decision", SqlDbType.VarChar, req.Decision),
                SqlHelper.Param("@RequestingUserId", SqlDbType.Int, userId),
                SqlHelper.Param("@RequestingRole", SqlDbType.VarChar, roleCode),
                SqlHelper.Param("@ActingUserName", SqlDbType.NVarChar, actingUserName),
                SqlHelper.Param("@CorrelationId", SqlDbType.UniqueIdentifier, correlationId),
                SqlHelper.Param("@Remarks", SqlDbType.NVarChar, req.Remarks)
            ],
            ct);
}
