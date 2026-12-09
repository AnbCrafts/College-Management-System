namespace CMS.DataAccess.Core;

/// <summary>
/// Authoritative catalog of all CMS schema stored procedures.
/// Zero inline SQL is permitted in application code.
/// </summary>
public static class StoredProcedures
{
    // System / Health
    public const string SysPing = "CMS.usp_SYS_Ping";
    public const string SysNextSequenceValue = "CMS.usp_SYS_NextSequenceValue";

    // Platform & Multi-Tenancy
    public const string PltUserValidateLogin = "CMS.usp_PLT_User_ValidateLogin";
    public const string PltUserRecordLoginAttempt = "CMS.usp_PLT_User_RecordLoginAttempt";
    public const string PltPlanCrud = "CMS.usp_PLT_Plan_CRUD";
    public const string PltOnboardingSubmit = "CMS.usp_PLT_Onboarding_Submit";
    public const string PltOnboardingQuery = "CMS.usp_PLT_Onboarding_Query";
    public const string PltOnboardingVerifyForPayment = "CMS.usp_PLT_Onboarding_VerifyForPayment";
    public const string PltOnboardingApproveAndProvision = "CMS.usp_PLT_Onboarding_ApproveAndProvision";
    public const string PltOnboardingCompletePaymentAndProvision = "CMS.usp_PLT_Onboarding_CompletePaymentAndProvision";
    public const string PltOnboardingReject = "CMS.usp_PLT_Onboarding_Reject";
    public const string PltTenantListAndActivity = "CMS.usp_PLT_Tenant_ListAndActivity";
    public const string PltTenantUpdateStatus = "CMS.usp_PLT_Tenant_UpdateStatus";
    public const string PltTenantResolve = "CMS.usp_PLT_Tenant_Resolve";
    public const string PltTenantGetUsage = "CMS.usp_PLT_Tenant_GetUsage";
    public const string PltPaymentListPendingForReconcile = "CMS.usp_PLT_Payment_ListPendingForReconcile";
    public const string PltDashboardOverview = "CMS.usp_PLT_Dashboard_Overview";
    public const string PltWorkerRunScheduledJob = "CMS.usp_PLT_Worker_RunScheduledJob";

    // Auth & RBAC
    public const string AuthValidateLogin = "CMS.usp_AUTH_User_ValidateLogin";
    public const string AuthRecordLoginAttempt = "CMS.usp_AUTH_User_RecordLoginAttempt";
    public const string AuthRefreshTokenRotate = "CMS.usp_AUTH_RefreshToken_Rotate";
    public const string AuthOtpCreate = "CMS.usp_AUTH_Otp_Create";
    public const string AuthOtpVerify = "CMS.usp_AUTH_Otp_Verify";
    public const string AuthOtpResend = "CMS.usp_AUTH_Otp_Resend";
    public const string AuthSessionRevoke = "CMS.usp_AUTH_Session_Revoke";
    public const string AuthSessionListByUser = "CMS.usp_AUTH_Session_ListByUser";
    public const string AuthLoginHistoryListByUser = "CMS.usp_AUTH_LoginHistory_ListByUser";
    public const string AuthUserGetProfile = "CMS.usp_AUTH_User_GetProfile";
    public const string AuthPasswordResetOrChange = "CMS.usp_AUTH_Password_ResetOrChange";
    public const string AuthUserSearch = "CMS.usp_AUTH_User_Search";
    public const string AuthUserUpsert = "CMS.usp_AUTH_User_Upsert";
    public const string AuthUserAdminAction = "CMS.usp_AUTH_User_AdminAction";
    public const string AuthRolePermissionsManage = "CMS.usp_AUTH_Role_PermissionsManage";

    // Master Data
    public const string MstAcademicYearActivate = "CMS.usp_MST_AcademicYear_Activate";
    public const string MstCatalogCrud = "CMS.usp_MST_Catalog_CRUD";
    public const string MstGradeSchemeManage = "CMS.usp_MST_GradeScheme_Manage";
    public const string MstInstitutionProfileGetUpdate = "CMS.usp_MST_InstitutionProfile_GetUpdate";
    public const string MstCatalogBulkImport = "CMS.usp_MST_Catalog_BulkImport";

    // Admissions
    public const string AdmApplicationInsert = "CMS.usp_ADM_Application_Insert";
    public const string AdmApplicationTransitionStatus = "CMS.usp_ADM_Application_TransitionStatus";
    public const string AdmMeritListGenerate = "CMS.usp_ADM_MeritList_Generate";
    public const string AdmMeritListGet = "CMS.usp_ADM_MeritList_Get";
    public const string AdmApplicationConfirmToStudent = "CMS.usp_ADM_Application_ConfirmToStudent";
    public const string AdmApplicationSearch = "CMS.usp_ADM_Application_Search";
    public const string AdmApplicationGetDetail = "CMS.usp_ADM_Application_GetDetail";
    public const string AdmApplicationDocumentManage = "CMS.usp_ADM_ApplicationDocument_Manage";
    public const string AdmQuotaGetUpdate = "CMS.usp_ADM_Quota_GetUpdate";
    public const string AdmAnalyticsGet = "CMS.usp_ADM_Analytics_Get";

    // Student Information System (SIS)
    public const string StuStudentSearch = "CMS.usp_STU_Student_Search";
    public const string StuStudentGet360 = "CMS.usp_STU_Student_Get360";
    public const string StuPromotionExecute = "CMS.usp_STU_Promotion_Execute";
    public const string StuProfileUpdateRequestDecide = "CMS.usp_STU_ProfileUpdateRequest_Decide";
    public const string StuStudentUpsertAndStatus = "CMS.usp_STU_Student_UpsertAndStatus";
    public const string StuGuardianLink = "CMS.usp_STU_Guardian_Link";
    public const string StuDocumentManage = "CMS.usp_STU_Document_Manage";
    public const string StuProfileUpdateRequestSubmitList = "CMS.usp_STU_ProfileUpdateRequest_SubmitList";

    // Faculty & Staff
    public const string FacLeaveApply = "CMS.usp_FAC_Leave_Apply";
    public const string FacLeaveDecide = "CMS.usp_FAC_Leave_Decide";
    public const string FacEmployeeManage = "CMS.usp_FAC_Employee_Manage";
    public const string FacSubjectAllocationManage = "CMS.usp_FAC_SubjectAllocation_Manage";
    public const string FacLeaveQueryAndTypes = "CMS.usp_FAC_Leave_QueryAndTypes";
    public const string FacFeedbackCycleManage = "CMS.usp_FAC_FeedbackCycle_Manage";
    public const string FacFeedbackSubmit = "CMS.usp_FAC_Feedback_Submit";
    public const string FacWorkloadAndFeedbackReport = "CMS.usp_FAC_WorkloadAndFeedback_Report";

    // Timetable
    public const string TtEntryUpsert = "CMS.usp_TT_Entry_Upsert";
    public const string TtTimetableGet = "CMS.usp_TT_Timetable_Get";
    public const string TtReferenceCrud = "CMS.usp_TT_Reference_CRUD";
    public const string TtSubstitutionManage = "CMS.usp_TT_Substitution_Manage";

    // Attendance
    public const string AttAttendanceSaveBulk = "CMS.usp_ATT_Attendance_SaveBulk";
    public const string AttReportShortage = "CMS.usp_ATT_Report_Shortage";
    public const string AttBiometricSyncBatch = "CMS.usp_ATT_Biometric_SyncBatch";
    public const string AttSessionGetAndEdit = "CMS.usp_ATT_Session_GetAndEdit";
    public const string AttEditRequestManage = "CMS.usp_ATT_EditRequest_Manage";
    public const string AttStudentSummaryAndAlerts = "CMS.usp_ATT_StudentSummaryAndAlerts";
    public const string AttCondonationManage = "CMS.usp_ATT_Condonation_Manage";
    public const string AttReportsAndStaffQuery = "CMS.usp_ATT_ReportsAndStaffQuery";

    // Communication / Outbox
    public const string ComNotificationsDequeueBatch = "CMS.usp_COM_Notifications_DequeueBatch";
    public const string ComNotificationQueryAndRead = "CMS.usp_COM_Notification_QueryAndRead";
    public const string ComNoticeManage = "CMS.usp_COM_Notice_Manage";
    public const string ComTemplateAndEventManage = "CMS.usp_COM_TemplateAndEvent_Manage";
    public const string ComGrievanceManage = "CMS.usp_COM_Grievance_Manage";

    // Hostel & Transport
    public const string HstRoomAllocate = "CMS.usp_HST_Room_Allocate";
    public const string HstHostelAndRoomManage = "CMS.usp_HST_HostelAndRoom_Manage";
    public const string HstAllocationQueryVacateMess = "CMS.usp_HST_Allocation_QueryVacateMess";
    public const string TrnRouteAllocate = "CMS.usp_TRN_Route_Allocate";
    public const string TrnNetworkManage = "CMS.usp_TRN_Network_Manage";
    public const string TrnAllocationQueryAndVacate = "CMS.usp_TRN_Allocation_QueryAndVacate";

    // Library
    public const string LibBookIssue = "CMS.usp_LIB_Book_Issue";
    public const string LibBookReturn = "CMS.usp_LIB_Book_Return";
    public const string LibCatalogManage = "CMS.usp_LIB_Catalog_Manage";
    public const string LibIssueRenewAndQuery = "CMS.usp_LIB_Issue_RenewAndQuery";
    public const string LibReservationManage = "CMS.usp_LIB_Reservation_Manage";
    public const string LibMemberManage = "CMS.usp_LIB_Member_Manage";

    // Portal & Student Self-Service
    public const string PorDashboardGet = "CMS.usp_POR_Dashboard_Get";

    // Fees & Finance & Idempotency
    public const string FeeStructureManage = "CMS.usp_FEE_Structure_Manage";
    public const string FeeDemandGenerate = "CMS.usp_FEE_Demand_Generate";
    public const string FeeDemandCreateManual = "CMS.usp_FEE_Demand_CreateManual";
    public const string FeeDemandAndDuesQuery = "CMS.usp_FEE_DemandAndDues_Query";
    public const string FeeConcessionManage = "CMS.usp_FEE_Concession_Manage";
    public const string FeePaymentInsert = "CMS.usp_FEE_Payment_Insert";
    public const string FeeWebhookProcess = "CMS.usp_FEE_Webhook_Process";
    public const string FeePaymentQueryAndReceipt = "CMS.usp_FEE_Payment_QueryAndReceipt";
    public const string FeeLateFeeManageAndApply = "CMS.usp_FEE_LateFee_ManageAndApply";
    public const string FeeReminderQueueBatch = "CMS.usp_FEE_Reminder_QueueBatch";
    public const string FeeRefundManage = "CMS.usp_FEE_Refund_Manage";
    public const string FeeReportsAndTallyExport = "CMS.usp_FEE_ReportsAndTallyExport";
    public const string SysIdempotencyKeyCheckAndSave = "CMS.usp_SYS_IdempotencyKey_CheckAndSave";

    // Examinations & Results
    public const string ExmExamAndScheduleManage = "CMS.usp_EXM_ExamAndSchedule_Manage";
    public const string ExmHallTicketGenerate = "CMS.usp_EXM_HallTicket_Generate";
    public const string ExmHallTicketQuery = "CMS.usp_EXM_HallTicket_Query";
    public const string ExmMarksQueryAndLock = "CMS.usp_EXM_Marks_QueryAndLock";
    public const string ExmMarksSaveBulk = "CMS.usp_EXM_Marks_SaveBulk";
    public const string ExmRevaluationManage = "CMS.usp_EXM_Revaluation_Manage";
    public const string ExmResultProcess = "CMS.usp_EXM_Result_Process";
    public const string ExmResultPublish = "CMS.usp_EXM_Result_Publish";
    public const string ExmResultGetStudent = "CMS.usp_EXM_Result_GetStudent";
    public const string ExmAnalyticsGet = "CMS.usp_EXM_Analytics_Get";
    public const string ExmBacklogsManage = "CMS.usp_EXM_Backlogs_Manage";

    // Reports & Audit
    public const string RptDashboardAdmin = "CMS.usp_RPT_Dashboard_Admin";
    public const string RptStandardAndRegulatoryGet = "CMS.usp_RPT_StandardAndRegulatory_Get";
    public const string AudAuditLogSearch = "CMS.usp_AUD_AuditLog_Search";
    public const string AudAuditLogInsert = "CMS.usp_AUD_AuditLog_Insert";
}
