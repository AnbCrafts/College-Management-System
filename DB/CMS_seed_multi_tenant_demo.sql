/* ============================================================================
   AcademixOne Multi-Tenant Demo Seed Script (3 Colleges x 3 SaaS Plans)
   ----------------------------------------------------------------------------
   Colleges:
     1. academixone  (ACADEMIXONE)  -> ENTERPRISE (PlanId = 3) [all modules + BIO]
     2. mitpune    (MITPUNE)    -> GROWTH     (PlanId = 2) [LIB, HST, TRN; blocks BIO]
     3. vidyapeeth (VIDYAPEETH) -> STARTER    (PlanId = 1) [core only; blocks LIB, HST, TRN, BIO]

   Shared Password for ALL 11 DevQuickRoles users across all 3 colleges:
     Cms@12345
   Run with:
     sqlcmd -S . -d CMS -E -I -b -i DB\CMS_seed_multi_tenant_demo.sql
   ============================================================================ */

SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   TENANT 1: academixone (ACADEMIXONE) - ENTERPRISE PLAN (Enrichment)
   ============================================================================ */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
BEGIN TRY
    BEGIN TRAN;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = 1;

    DECLARE @T1 INT = 1;
    DECLARE @T1_PassHash NVARCHAR(200) = N'PBKDF2-SHA256$600000$ma096c7YfxRUaIFyJIWevw==$weO4VeyJ7o+shFr5pK2dPM1zj6F+TXspahBY5dC8KpE=';
    DECLARE @T1_PlanEnt INT = (SELECT PlanId FROM CMS.Plans WHERE Code = 'ENTERPRISE' AND isDeleted = 0);

    -- Ensure ACADEMIXONE is active on ENTERPRISE
    UPDATE CMS.Tenants
    SET PlanId = @T1_PlanEnt, Status = 'Active', updatedBy = N'seed', updatedAt = SYSUTCDATETIME()
    WHERE TenantId = @T1 AND PlanId <> @T1_PlanEnt;

    UPDATE CMS.TenantSubscriptions
    SET PlanId = @T1_PlanEnt, AmountInr = 399999.00, Status = 'Active', updatedBy = N'seed', updatedAt = SYSUTCDATETIME()
    WHERE TenantId = @T1 AND Status = 'Active' AND isDeleted = 0 AND PlanId <> @T1_PlanEnt;

    -- Ensure all 11 DevQuickRoles users in Tenant 1 are active & usable with Cms@12345
    UPDATE CMS.Users
    SET PasswordHash = @T1_PassHash, MustChangePassword = 0, IsActive = 1, active = 1, FailedAttempts = 0, LockoutUntil = NULL
    WHERE TenantId = @T1 AND isDeleted = 0
      AND UserName IN (N'admin',N'principal',N'registrar',N'hod.cse',N'fac.arjun',N'exam.ctrl',N'acc.neha',N'lib.karan',N'warden.ravi',N'stu.ananya',N'par.rajesh');

    DECLARE @T1_YearId INT = (SELECT TOP 1 AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @T1 AND IsActive = 1 AND isDeleted = 0);
    DECLARE @T1_ProgCseId INT = (SELECT TOP 1 ProgramId FROM CMS.Programs WHERE TenantId = @T1 AND Code = N'BTECH-CSE' AND isDeleted = 0);
    DECLARE @T1_ProgMbaId INT = (SELECT TOP 1 ProgramId FROM CMS.Programs WHERE TenantId = @T1 AND Code = N'MBA' AND isDeleted = 0);
    DECLARE @T1_SecAId INT = (SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @T1 AND ProgramId = @T1_ProgCseId AND AcademicYearId = @T1_YearId AND Name = N'A' AND isDeleted = 0);
    DECLARE @T1_SecBId INT = (SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @T1 AND ProgramId = @T1_ProgCseId AND AcademicYearId = @T1_YearId AND Name = N'B' AND isDeleted = 0);
    DECLARE @T1_SecMbaId INT = (SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @T1 AND ProgramId = @T1_ProgMbaId AND AcademicYearId = @T1_YearId AND Name = N'A' AND isDeleted = 0);

    DECLARE @T1_Emp1 INT = (SELECT TOP 1 EmployeeId FROM CMS.Employees WHERE TenantId = @T1 AND EmployeeCode = N'EMP-001' AND isDeleted = 0);
    DECLARE @T1_Emp2 INT = (SELECT TOP 1 EmployeeId FROM CMS.Employees WHERE TenantId = @T1 AND EmployeeCode = N'EMP-002' AND isDeleted = 0);
    DECLARE @T1_Emp3 INT = (SELECT TOP 1 EmployeeId FROM CMS.Employees WHERE TenantId = @T1 AND EmployeeCode = N'EMP-003' AND isDeleted = 0);

    DECLARE @T1_AdminUid INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @T1 AND UserName = N'admin' AND isDeleted = 0);
    DECLARE @T1_FacUid INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @T1 AND UserName = N'fac.arjun' AND isDeleted = 0);
    DECLARE @T1_ExcUid INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @T1 AND UserName = N'exam.ctrl' AND isDeleted = 0);
    DECLARE @T1_AccUid INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @T1 AND UserName = N'acc.neha' AND isDeleted = 0);
    DECLARE @T1_StuUid INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @T1 AND UserName = N'stu.ananya' AND isDeleted = 0);

    DECLARE @T1_Cs101 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'CS101' AND isDeleted = 0);
    DECLARE @T1_Cs102 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'CS102' AND isDeleted = 0);
    DECLARE @T1_Cs103 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'CS103' AND isDeleted = 0);
    DECLARE @T1_Cs104 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'CS104L' AND isDeleted = 0);
    DECLARE @T1_Mb101 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'MB101' AND isDeleted = 0);
    DECLARE @T1_Mb102 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @T1 AND Code = N'MB102' AND isDeleted = 0);

    DECLARE @T1_P1 INT = (SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @T1 AND PeriodNo = 1 AND isDeleted = 0);
    DECLARE @T1_P2 INT = (SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @T1 AND PeriodNo = 2 AND isDeleted = 0);
    DECLARE @T1_P3 INT = (SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @T1 AND PeriodNo = 3 AND isDeleted = 0);
    DECLARE @T1_P4 INT = (SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @T1 AND PeriodNo = 4 AND isDeleted = 0);
    DECLARE @T1_Room1 INT = (SELECT TOP 1 RoomId FROM CMS.Rooms WHERE TenantId = @T1 AND Code = N'LH-101' AND isDeleted = 0);
    DECLARE @T1_Room2 INT = (SELECT TOP 1 RoomId FROM CMS.Rooms WHERE TenantId = @T1 AND Code = N'LH-102' AND isDeleted = 0);
    DECLARE @T1_Lab1 INT = (SELECT TOP 1 RoomId FROM CMS.Rooms WHERE TenantId = @T1 AND Code = N'CSE-LAB1' AND isDeleted = 0);

    -- SubjectAllocations & TimetableEntries for Section B and MBA A
    IF @T1_SecBId IS NOT NULL AND @T1_Cs101 IS NOT NULL AND @T1_Emp2 IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations WHERE TenantId = @T1 AND CourseId = @T1_Cs101 AND SectionId = @T1_SecBId AND AcademicYearId = @T1_YearId AND EmployeeId = @T1_Emp2 AND isDeleted = 0)
            INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, TenantId, createdBy)
            VALUES (@T1_Emp2, @T1_Cs101, @T1_SecBId, @T1_YearId, 4, @T1, N'seed');

        IF @T1_Room2 IS NOT NULL AND @T1_P2 IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND SectionId = @T1_SecBId AND DayOfWeek = 1 AND PeriodId = @T1_P2 AND isDeleted = 0)
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND EmployeeId = @T1_Emp2 AND DayOfWeek = 1 AND PeriodId = @T1_P2 AND isDeleted = 0)
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND RoomId = @T1_Room2 AND DayOfWeek = 1 AND PeriodId = @T1_P2 AND isDeleted = 0)
            INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, DayOfWeek, PeriodId, CourseId, EmployeeId, RoomId, TenantId, createdBy)
            VALUES (@T1_YearId, @T1_SecBId, 1, @T1_P2, @T1_Cs101, @T1_Emp2, @T1_Room2, @T1, N'seed');
    END

    IF @T1_SecMbaId IS NOT NULL AND @T1_Mb101 IS NOT NULL AND @T1_Emp3 IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations WHERE TenantId = @T1 AND CourseId = @T1_Mb101 AND SectionId = @T1_SecMbaId AND AcademicYearId = @T1_YearId AND EmployeeId = @T1_Emp3 AND isDeleted = 0)
            INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, TenantId, createdBy)
            VALUES (@T1_Emp3, @T1_Mb101, @T1_SecMbaId, @T1_YearId, 4, @T1, N'seed');

        IF @T1_Room2 IS NOT NULL AND @T1_P3 IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND SectionId = @T1_SecMbaId AND DayOfWeek = 2 AND PeriodId = @T1_P3 AND isDeleted = 0)
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND EmployeeId = @T1_Emp3 AND DayOfWeek = 2 AND PeriodId = @T1_P3 AND isDeleted = 0)
           AND NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND RoomId = @T1_Room2 AND DayOfWeek = 2 AND PeriodId = @T1_P3 AND isDeleted = 0)
            INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, DayOfWeek, PeriodId, CourseId, EmployeeId, RoomId, TenantId, createdBy)
            VALUES (@T1_YearId, @T1_SecMbaId, 2, @T1_P3, @T1_Mb101, @T1_Emp3, @T1_Room2, @T1, N'seed');
    END

    -- Ensure Exam 1 schedules exist for all BTECH-CSE courses (so Marks Entry always finds a schedule!)
    DECLARE @T1_Exm1 INT = (SELECT TOP 1 ExamId FROM CMS.Exams WHERE TenantId = @T1 AND ProgramId = @T1_ProgCseId AND Status <> 'Draft' AND isDeleted = 0 ORDER BY ExamId);
    DECLARE @T1_EtInt INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T1 AND Category = 'Internal' AND isDeleted = 0 ORDER BY ExamTypeId);
    DECLARE @T1_EtEse INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T1 AND Category = 'SemesterEnd' AND isDeleted = 0 ORDER BY ExamTypeId);

    IF @T1_Exm1 IS NOT NULL AND @T1_EtInt IS NOT NULL AND @T1_EtEse IS NOT NULL
    BEGIN
        -- Make Exam 1 MarksOpen so examiners can submit marks cleanly
        UPDATE CMS.Exams SET Status = 'MarksOpen', updatedBy = N'seed' WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND Status = 'Scheduled';

        IF @T1_Cs101 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtEse AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_Exm1, @T1_Cs101, @T1_EtEse, '2026-12-15', '10:00', '13:00', 70.00, @T1_Room1, @T1_Emp2, @T1, N'seed');
        IF @T1_Cs102 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND CourseId = @T1_Cs102 AND ExamTypeId = @T1_EtInt AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_Exm1, @T1_Cs102, @T1_EtInt, '2026-11-12', '10:00', '11:30', 30.00, @T1_Room1, @T1_Emp1, @T1, N'seed');
        IF @T1_Cs102 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND CourseId = @T1_Cs102 AND ExamTypeId = @T1_EtEse AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_Exm1, @T1_Cs102, @T1_EtEse, '2026-12-17', '10:00', '13:00', 70.00, @T1_Room1, @T1_Emp1, @T1, N'seed');
        IF @T1_Cs103 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND CourseId = @T1_Cs103 AND ExamTypeId = @T1_EtEse AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_Exm1, @T1_Cs103, @T1_EtEse, '2026-12-19', '10:00', '13:00', 70.00, @T1_Room2, @T1_Emp2, @T1, N'seed');
        IF @T1_Cs104 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_Exm1 AND CourseId = @T1_Cs104 AND ExamTypeId = @T1_EtInt AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_Exm1, @T1_Cs104, @T1_EtInt, '2026-11-18', '14:00', '16:00', 50.00, @T1_Lab1, @T1_Emp2, @T1, N'seed');

        -- HallTickets for first 10 students in Exam 1
        INSERT INTO CMS.HallTickets (ExamId, StudentId, HallTicketNo, IsEligible, WithheldReason, TenantId, createdBy)
        SELECT TOP 10 @T1_Exm1, s.StudentId, CONCAT(N'HT-2026-', RIGHT('0000' + CAST(s.StudentId AS VARCHAR(10)), 4)), 1, NULL, @T1, N'seed'
        FROM CMS.Students s
        WHERE s.TenantId = @T1 AND s.ProgramId = @T1_ProgCseId AND s.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM CMS.HallTickets ht WHERE ht.TenantId = @T1 AND ht.ExamId = @T1_Exm1 AND ht.StudentId = s.StudentId AND ht.isDeleted = 0)
        ORDER BY s.StudentId;
    END

    -- Create a Published Mid-Term Exam for Tenant 1 so Results & Revaluations render immediately
    IF NOT EXISTS (SELECT 1 FROM CMS.Exams WHERE TenantId = @T1 AND Name = N'BTECH-CSE Sem 1 Mid-Term 2026-27' AND isDeleted = 0)
        INSERT INTO CMS.Exams (AcademicYearId, SemesterNo, ProgramId, Name, Status, TenantId, createdBy)
        VALUES (@T1_YearId, 1, @T1_ProgCseId, N'BTECH-CSE Sem 1 Mid-Term 2026-27', 'Published', @T1, N'seed');

    DECLARE @T1_PubExm INT = (SELECT TOP 1 ExamId FROM CMS.Exams WHERE TenantId = @T1 AND Name = N'BTECH-CSE Sem 1 Mid-Term 2026-27' AND isDeleted = 0);
    IF @T1_PubExm IS NOT NULL AND @T1_EtInt IS NOT NULL AND @T1_EtEse IS NOT NULL
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtInt AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_PubExm, @T1_Cs101, @T1_EtInt, '2026-09-20', '10:00', '11:30', 30.00, @T1_Room1, @T1_Emp2, @T1, N'seed');
        IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs102 AND ExamTypeId = @T1_EtInt AND isDeleted = 0)
            INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
            VALUES (@T1_PubExm, @T1_Cs102, @T1_EtInt, '2026-09-21', '10:00', '11:30', 30.00, @T1_Room1, @T1_Emp1, @T1, N'seed');

        DECLARE @T1_Sch1 INT = (SELECT TOP 1 ScheduleId FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtInt AND isDeleted = 0);
        DECLARE @T1_Sch2 INT = (SELECT TOP 1 ScheduleId FROM CMS.ExamSchedules WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs102 AND ExamTypeId = @T1_EtInt AND isDeleted = 0);

        -- Marks & Published Results for first 6 students
        DECLARE @T1_S1 INT = (SELECT TOP 1 StudentId FROM CMS.Students WHERE TenantId = @T1 AND EnrolmentNo = N'ENR-2026-000001' AND isDeleted = 0);
        DECLARE @T1_S2 INT = (SELECT TOP 1 StudentId FROM CMS.Students WHERE TenantId = @T1 AND EnrolmentNo = N'ENR-2026-000002' AND isDeleted = 0);
        DECLARE @T1_S3 INT = (SELECT TOP 1 StudentId FROM CMS.Students WHERE TenantId = @T1 AND EnrolmentNo = N'26ENR0101' AND isDeleted = 0);

        IF @T1_S1 IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtInt AND StudentId = @T1_S1 AND isDeleted = 0)
                INSERT INTO CMS.Marks (ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn, TenantId, createdBy)
                VALUES (@T1_PubExm, @T1_Cs101, @T1_EtInt, @T1_Sch1, @T1_S1, 27.50, 1, @T1_FacUid, SYSUTCDATETIME(), @T1_ExcUid, SYSUTCDATETIME(), @T1, N'seed');
            IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs102 AND ExamTypeId = @T1_EtInt AND StudentId = @T1_S1 AND isDeleted = 0)
                INSERT INTO CMS.Marks (ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn, TenantId, createdBy)
                VALUES (@T1_PubExm, @T1_Cs102, @T1_EtInt, @T1_Sch2, @T1_S1, 26.00, 1, @T1_FacUid, SYSUTCDATETIME(), @T1_ExcUid, SYSUTCDATETIME(), @T1, N'seed');

            IF NOT EXISTS (SELECT 1 FROM CMS.Results WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND StudentId = @T1_S1 AND isDeleted = 0)
                INSERT INTO CMS.Results (ExamId, StudentId, TotalMarks, Percentage, Sgpa, Cgpa, ResultStatus, BacklogCount, PublishedOn, TenantId, createdBy)
                VALUES (@T1_PubExm, @T1_S1, 178.50, 89.25, 9.20, 9.20, 'Pass', 0, SYSUTCDATETIME(), @T1, N'seed');

            DECLARE @T1_Res1 INT = (SELECT TOP 1 ResultId FROM CMS.Results WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND StudentId = @T1_S1 AND isDeleted = 0);
            IF @T1_Res1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ResultDetails WHERE TenantId = @T1 AND ResultId = @T1_Res1 AND CourseId = @T1_Cs101 AND isDeleted = 0)
                INSERT INTO CMS.ResultDetails (ResultId, CourseId, Credits, InternalMarks, ExternalMarks, TotalMarks, Grade, GradePoint, IsPass, TenantId, createdBy)
                VALUES (@T1_Res1, @T1_Cs101, 4.0, 27.50, 62.00, 89.50, N'A+', 9.50, 1, @T1, N'seed'),
                       (@T1_Res1, @T1_Cs102, 4.0, 26.00, 63.00, 89.00, N'A+', 9.50, 1, @T1, N'seed');
        END

        IF @T1_S2 IS NOT NULL
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtInt AND StudentId = @T1_S2 AND isDeleted = 0)
                INSERT INTO CMS.Marks (ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn, TenantId, createdBy)
                VALUES (@T1_PubExm, @T1_Cs101, @T1_EtInt, @T1_Sch1, @T1_S2, 22.00, 1, @T1_FacUid, SYSUTCDATETIME(), @T1_ExcUid, SYSUTCDATETIME(), @T1, N'seed');

            IF NOT EXISTS (SELECT 1 FROM CMS.Results WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND StudentId = @T1_S2 AND isDeleted = 0)
                INSERT INTO CMS.Results (ExamId, StudentId, TotalMarks, Percentage, Sgpa, Cgpa, ResultStatus, BacklogCount, PublishedOn, TenantId, createdBy)
                VALUES (@T1_PubExm, @T1_S2, 146.00, 73.00, 7.80, 7.80, 'Pass', 0, SYSUTCDATETIME(), @T1, N'seed');

            DECLARE @T1_MkS2 BIGINT = (SELECT TOP 1 MarkId FROM CMS.Marks WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND CourseId = @T1_Cs101 AND ExamTypeId = @T1_EtInt AND StudentId = @T1_S2 AND isDeleted = 0);
            IF @T1_MkS2 IS NOT NULL AND @T1_StuUid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Revaluations WHERE TenantId = @T1 AND MarkId = @T1_MkS2 AND isDeleted = 0)
                INSERT INTO CMS.Revaluations (MarkId, RequestedBy, OldMarks, NewMarks, Status, Remarks, TenantId, createdBy)
                VALUES (@T1_MkS2, @T1_StuUid, 22.00, NULL, 'Pending', N'Request re-totalling for Q3 section B', @T1, N'seed');
        END

        IF @T1_S3 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Results WHERE TenantId = @T1 AND ExamId = @T1_PubExm AND StudentId = @T1_S3 AND isDeleted = 0)
            INSERT INTO CMS.Results (ExamId, StudentId, TotalMarks, Percentage, Sgpa, Cgpa, ResultStatus, BacklogCount, PublishedOn, TenantId, createdBy)
            VALUES (@T1_PubExm, @T1_S3, 162.00, 81.00, 8.50, 8.50, 'Pass', 0, SYSUTCDATETIME(), @T1, N'seed');
    END

    -- AttendanceAlerts (<75%) & AttendanceEditRequests
    IF @T1_S2 IS NOT NULL AND @T1_Cs101 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceAlerts WHERE TenantId = @T1 AND StudentId = @T1_S2 AND CourseId = @T1_Cs101 AND isDeleted = 0)
        INSERT INTO CMS.AttendanceAlerts (StudentId, CourseId, RecordedPercent, ThresholdPercent, TenantId, createdBy)
        VALUES (@T1_S2, @T1_Cs101, 66.50, 75.00, @T1, N'seed');
    IF @T1_S3 IS NOT NULL AND @T1_Cs102 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceAlerts WHERE TenantId = @T1 AND StudentId = @T1_S3 AND CourseId = @T1_Cs102 AND isDeleted = 0)
        INSERT INTO CMS.AttendanceAlerts (StudentId, CourseId, RecordedPercent, ThresholdPercent, TenantId, createdBy)
        VALUES (@T1_S3, @T1_Cs102, 71.25, 75.00, @T1, N'seed');

    DECLARE @T1_AttSessId BIGINT = (SELECT TOP 1 SessionId FROM CMS.AttendanceSessions WHERE TenantId = @T1 AND isDeleted = 0 ORDER BY SessionId DESC);
    IF @T1_AttSessId IS NOT NULL AND @T1_FacUid IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceEditRequests WHERE TenantId = @T1 AND SessionId = @T1_AttSessId AND isDeleted = 0)
        INSERT INTO CMS.AttendanceEditRequests (SessionId, RequestedBy, Reason, Status, TenantId, createdBy)
        VALUES (@T1_AttSessId, @T1_FacUid, N'Student 26ENR0101 was on official hackathon duty', 'Pending', @T1, N'seed');

    -- Concessions
    DECLARE @T1_FhTuition INT = (SELECT TOP 1 FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @T1 AND Code = N'TUITION' AND isDeleted = 0);
    IF @T1_S1 IS NOT NULL AND @T1_FhTuition IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Concessions WHERE TenantId = @T1 AND StudentId = @T1_S1 AND AcademicYearId = @T1_YearId AND isDeleted = 0)
        INSERT INTO CMS.Concessions (StudentId, FeeHeadId, AcademicYearId, Type, AmountOrPercent, IsPercent, Reason, Status, ApprovedBy, DecisionOn, Remarks, TenantId, createdBy)
        VALUES (@T1_S1, @T1_FhTuition, @T1_YearId, 'Scholarship', 15000.00, 0, N'Merit Top-5% Entrance Scholarship', 'Approved', @T1_AccUid, SYSUTCDATETIME(), N'Verified rank certificate', @T1, N'seed');
    IF @T1_S2 IS NOT NULL AND @T1_FhTuition IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Concessions WHERE TenantId = @T1 AND StudentId = @T1_S2 AND AcademicYearId = @T1_YearId AND isDeleted = 0)
        INSERT INTO CMS.Concessions (StudentId, FeeHeadId, AcademicYearId, Type, AmountOrPercent, IsPercent, Reason, Status, Remarks, TenantId, createdBy)
        VALUES (@T1_S2, @T1_FhTuition, @T1_YearId, 'Concession', 10.00, 1, N'Sports Quota National Level Representation', 'Pending', N'Awaiting sports director endorsement', @T1, N'seed');

    -- Library Reservation
    DECLARE @T1_Book1 INT = (SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @T1 AND isDeleted = 0 ORDER BY BookId);
    DECLARE @T1_Mem1 INT = (SELECT TOP 1 MemberId FROM CMS.Members WHERE TenantId = @T1 AND MemberType = 'Student' AND isDeleted = 0 ORDER BY MemberId);
    IF @T1_Book1 IS NOT NULL AND @T1_Mem1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Reservations WHERE TenantId = @T1 AND BookId = @T1_Book1 AND MemberId = @T1_Mem1 AND isDeleted = 0)
        INSERT INTO CMS.Reservations (BookId, MemberId, Status, TenantId, createdBy)
        VALUES (@T1_Book1, @T1_Mem1, 'Active', @T1, N'seed');

    -- BiometricSyncLogs & EmployeeAttendance (ENTERPRISE BIMETRIC MODULE!)
    IF NOT EXISTS (SELECT 1 FROM CMS.BiometricSyncLogs WHERE TenantId = @T1 AND BatchRef = N'ANB-BIO-BATCH-001' AND isDeleted = 0)
        INSERT INTO CMS.BiometricSyncLogs (DeviceId, SourceType, BatchRef, WatermarkTimestamp, RecordsRead, RecordsInserted, RecordsSkippedDuplicate, RecordsFailed, Status, TenantId, createdBy)
        VALUES (N'ANB-MAIN-GATE-01', 'PushApi', N'ANB-BIO-BATCH-001', DATEADD(DAY, -1, SYSUTCDATETIME()), 3, 3, 0, 0, 'Completed', @T1, N'seed'),
               (N'ANB-CSE-BLOCK-02', 'PushApi', N'ANB-BIO-BATCH-002', SYSUTCDATETIME(), 4, 3, 1, 0, 'Completed', @T1, N'seed');

    DECLARE @T1_SyncId BIGINT = (SELECT TOP 1 SyncLogId FROM CMS.BiometricSyncLogs WHERE TenantId = @T1 AND BatchRef = N'ANB-BIO-BATCH-002' AND isDeleted = 0);
    DECLARE @T1_Today DATE = CAST(SYSUTCDATETIME() AS DATE);
    IF @T1_Emp1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.EmployeeAttendance WHERE TenantId = @T1 AND EmployeeId = @T1_Emp1 AND AttendanceDate = @T1_Today AND isDeleted = 0)
        INSERT INTO CMS.EmployeeAttendance (EmployeeId, AttendanceDate, InTime, OutTime, Status, Source, DeviceId, LastSyncLogId, TenantId, createdBy)
        VALUES (@T1_Emp1, @T1_Today, DATEADD(HOUR, 9, CAST(@T1_Today AS DATETIME2)), DATEADD(HOUR, 17, CAST(@T1_Today AS DATETIME2)), 'Present', 'Biometric', N'ANB-MAIN-GATE-01', @T1_SyncId, @T1, N'seed');
    IF @T1_Emp2 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.EmployeeAttendance WHERE TenantId = @T1 AND EmployeeId = @T1_Emp2 AND AttendanceDate = @T1_Today AND isDeleted = 0)
        INSERT INTO CMS.EmployeeAttendance (EmployeeId, AttendanceDate, InTime, OutTime, Status, Source, DeviceId, LastSyncLogId, TenantId, createdBy)
        VALUES (@T1_Emp2, @T1_Today, DATEADD(HOUR, 9, CAST(@T1_Today AS DATETIME2)), DATEADD(HOUR, 16, CAST(@T1_Today AS DATETIME2)), 'Present', 'Biometric', N'ANB-CSE-BLOCK-02', @T1_SyncId, @T1, N'seed');

    -- Active FeedbackCycle
    IF NOT EXISTS (SELECT 1 FROM CMS.FeedbackCycles WHERE TenantId = @T1 AND AcademicYearId = @T1_YearId AND isDeleted = 0)
        INSERT INTO CMS.FeedbackCycles (AcademicYearId, SemesterNo, Name, StartDate, EndDate, IsActive, QuestionsJson, TenantId, createdBy)
        VALUES (@T1_YearId, 1, N'Sem 1 Mid-Term Faculty Feedback 2026-27', '2026-10-01', '2026-12-31', 1, N'[{"q":"Clarity of concepts and lectures","scale":"1-5"},{"q":"Practical lab guidance & doubt resolution","scale":"1-5"}]', @T1, N'seed');

    -- Clean leftover empty Postman-generated MeritLists (0 candidates on test programs) & seed 2026-27 BTECH-CSE MeritList
    UPDATE ml
    SET ml.isDeleted = 1, ml.updatedBy = N'seed'
    FROM CMS.MeritLists ml
    WHERE ml.TenantId = @T1 AND ml.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.MeritListItems mli WHERE mli.MeritListId = ml.MeritListId AND mli.isDeleted = 0);

    IF @T1_ProgCseId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.MeritLists WHERE TenantId = @T1 AND ProgramId = @T1_ProgCseId AND AcademicYearId = @T1_YearId AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.MeritLists (ProgramId, AcademicYearId, CriteriaJson, Status, TenantId, createdBy)
        VALUES (@T1_ProgCseId, @T1_YearId, N'{"prevMarksWeight":0.4,"entranceWeight":0.6,"round":1}', 'Published', @T1, N'seed');

        DECLARE @T1_Ml INT = SCOPE_IDENTITY();
        INSERT INTO CMS.MeritListItems (MeritListId, ApplicationId, [Rank], Score, Category, QuotaType, TenantId, createdBy)
        SELECT @T1_Ml, ap.ApplicationId,
               ROW_NUMBER() OVER (ORDER BY (ap.PreviousMarksPercent * 0.4 + COALESCE(ap.EntranceScore, 0) * 0.6) DESC, ap.ApplicationId),
               CAST((ap.PreviousMarksPercent * 0.4 + COALESCE(ap.EntranceScore, 0) * 0.6) AS DECIMAL(7,2)),
               ap.Category, 'Merit', @T1, N'seed'
        FROM CMS.Applications ap
        WHERE ap.TenantId = @T1 AND ap.ProgramId = @T1_ProgCseId AND ap.AcademicYearId = @T1_YearId
          AND ap.Status IN ('Verified','Shortlisted') AND ap.isDeleted = 0;
    END

    -- Multi-month Payments so MonthlyCollectionTrend renders a full trend line on Dashboard
    ;WITH PaidSample AS (
        SELECT TOP 4 ROW_NUMBER() OVER (ORDER BY d.DemandId) AS Rn, d.DemandId, d.StudentId, d.PaidAmount
        FROM CMS.StudentFeeDemands d
        WHERE d.TenantId = @T1 AND d.Status = 'Paid' AND d.PaidAmount > 0 AND d.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM CMS.PaymentDetails pd WHERE pd.DemandId = d.DemandId AND pd.isDeleted = 0)
        ORDER BY d.DemandId
    )
    INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
    SELECT CONCAT(N'RCP26A-0', CAST(7 + ps.Rn AS VARCHAR(2)), N'01'),
           ps.StudentId,
           CASE ps.Rn WHEN 1 THEN 'Online' WHEN 2 THEN 'DD' WHEN 3 THEN 'Online' ELSE 'Cash' END,
           ps.PaidAmount,
           CASE ps.Rn WHEN 1 THEN '2026-08-14' WHEN 2 THEN '2026-09-12' WHEN 3 THEN '2026-10-16' ELSE '2026-11-18' END,
           'Success',
           @T1_AccUid,
           @T1,
           N'seed'
    FROM PaidSample ps
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Payments p WHERE p.TenantId = @T1 AND p.ReceiptNo = CONCAT(N'RCP26A-0', CAST(7 + ps.Rn AS VARCHAR(2)), N'01') AND p.isDeleted = 0);

    INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy)
    SELECT p.PaymentId,
           (SELECT TOP 1 d.DemandId FROM CMS.StudentFeeDemands d WHERE d.TenantId = @T1 AND d.StudentId = p.StudentId AND d.Status = 'Paid' AND d.PaidAmount = p.TotalAmount AND d.isDeleted = 0),
           p.TotalAmount,
           @T1,
           N'seed'
    FROM CMS.Payments p
    WHERE p.TenantId = @T1 AND p.ReceiptNo LIKE N'RCP26A-0%' AND p.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.PaymentDetails pd WHERE pd.PaymentId = p.PaymentId AND pd.isDeleted = 0)
      AND EXISTS (SELECT 1 FROM CMS.StudentFeeDemands d WHERE d.TenantId = @T1 AND d.StudentId = p.StudentId AND d.Status = 'Paid' AND d.PaidAmount = p.TotalAmount AND d.isDeleted = 0);

    -- Sync TenantSequences safely above existing row counts
    UPDATE CMS.TenantSequences SET CurrentValue = CASE WHEN CurrentValue < 500 THEN 500 ELSE CurrentValue END WHERE TenantId = @T1 AND SequenceName IN ('ReceiptNo','ApplicationNo','EnrolmentNo','HallTicketNo');

    COMMIT TRAN;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    THROW;
END CATCH;
GO

/* ============================================================================
   TENANT 2: mitpune (MITPUNE) - MIT Academy of Engineering, Pune - GROWTH PLAN
   ============================================================================ */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
BEGIN TRY
    BEGIN TRAN;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

    DECLARE @T2_PlanGrowth INT = (SELECT PlanId FROM CMS.Plans WHERE Code = 'GROWTH' AND isDeleted = 0);
    DECLARE @T2_PassHash NVARCHAR(200) = N'PBKDF2-SHA256$600000$ma096c7YfxRUaIFyJIWevw==$weO4VeyJ7o+shFr5pK2dPM1zj6F+TXspahBY5dC8KpE=';

    IF NOT EXISTS (SELECT 1 FROM CMS.Tenants WHERE Slug = N'mitpune' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Tenants (Slug, CollegeCode, Name, PlanId, Status, SubscriptionStartsOn, SubscriptionEndsOn, createdBy, logs)
        VALUES (N'mitpune', N'MITPUNE', N'MIT Academy of Engineering, Pune', @T2_PlanGrowth, 'Active', '2026-07-01', '2027-06-30', N'seed', N'Growth tier Pune campus');
    END

    DECLARE @T2 INT = (SELECT TenantId FROM CMS.Tenants WHERE Slug = N'mitpune' AND isDeleted = 0);
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @T2;

    IF NOT EXISTS (SELECT 1 FROM CMS.TenantSubscriptions WHERE TenantId = @T2 AND Status = 'Active' AND isDeleted = 0)
        INSERT INTO CMS.TenantSubscriptions (TenantId, PlanId, BillingCycle, AmountInr, StartsOn, EndsOn, Status, createdBy)
        VALUES (@T2, @T2_PlanGrowth, 'Annual', 199999.00, '2026-07-01', '2027-06-30', 'Active', N'seed');

    -- Sequences
    INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy)
    SELECT @T2, seq.SequenceName, 200, seq.Prefix, N'seed'
    FROM (VALUES ('ApplicationNo', N'MITAPP26'), ('EnrolmentNo', N'26MIT'), ('HallTicketNo', N'HT26M'), ('ReceiptNo', N'RCP26M')) seq(SequenceName, Prefix)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.TenantSequences ts WHERE ts.TenantId = @T2 AND ts.SequenceName = seq.SequenceName AND ts.isDeleted = 0);

    -- InstitutionProfile
    IF NOT EXISTS (SELECT 1 FROM CMS.InstitutionProfile WHERE TenantId = @T2 AND isDeleted = 0)
        INSERT INTO CMS.InstitutionProfile (Name, Address, LogoPath, Email, Phone, Website, PrimaryColorHex, Settings, TenantId, createdBy)
        VALUES (
            N'MIT Academy of Engineering, Pune',
            N'Alandi Road, Dehu Phata, Pune, Maharashtra - 412105',
            N'/images/academixone-icon.png',
            N'admissions@mitpune.edu.in',
            N'+91-20-30253500',
            N'https://www.mitpune.edu.in',
            '#0F4C81',
            N'{"attendanceThresholdPercent":75.00,"attendanceEditWindowHours":24,"maxUploadSizeBytes":2097152,"dateFormat":"dd-MMM-yyyy","currencyCode":"INR","twoFactorRequiredRoles":[],"lockoutMaxAttempts":5,"lockoutDurationMinutes":15,"passwordMinLength":8,"passwordHistoryCount":5,"hallTicketRequireClearDues":true,"hallTicketRequireMinAttendance":true}',
            @T2,
            N'seed'
        );

    -- Clone 11 Roles & RolePermissions from Tenant 1
    INSERT INTO CMS.Roles (RoleCode, RoleName, Description, TenantId, createdBy)
    SELECT r.RoleCode, r.RoleName, r.Description, @T2, N'seed'
    FROM CMS.Roles r
    WHERE r.TenantId = 1 AND r.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.Roles r2 WHERE r2.TenantId = @T2 AND r2.RoleCode = r.RoleCode AND r2.isDeleted = 0);

    INSERT INTO CMS.RolePermissions (RoleId, PermissionId, TenantId, createdBy)
    SELECT rNew.RoleId, rp.PermissionId, @T2, N'seed'
    FROM CMS.Roles rOld
    JOIN CMS.RolePermissions rp ON rp.RoleId = rOld.RoleId AND rp.TenantId = 1 AND rp.isDeleted = 0
    JOIN CMS.Roles rNew ON rNew.RoleCode = rOld.RoleCode AND rNew.TenantId = @T2 AND rNew.isDeleted = 0
    WHERE rOld.TenantId = 1 AND rOld.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.RolePermissions x WHERE x.TenantId = @T2 AND x.RoleId = rNew.RoleId AND x.PermissionId = rp.PermissionId AND x.isDeleted = 0);

    -- Academic Years & Semesters & GradeScheme
    IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE TenantId = @T2 AND Name = N'2025-26' AND isDeleted = 0)
        INSERT INTO CMS.AcademicYears (Name, StartDate, EndDate, IsActive, TenantId, createdBy) VALUES (N'2025-26', '2025-07-01', '2026-06-30', 0, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE TenantId = @T2 AND Name = N'2026-27' AND isDeleted = 0)
        INSERT INTO CMS.AcademicYears (Name, StartDate, EndDate, IsActive, TenantId, createdBy) VALUES (N'2026-27', '2026-07-01', '2027-06-30', 1, @T2, N'seed');

    DECLARE @T2_Yr INT = (SELECT AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @T2 AND IsActive = 1 AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Semesters WHERE TenantId = @T2 AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND isDeleted = 0)
        INSERT INTO CMS.Semesters (AcademicYearId, SemesterNo, Name, StartDate, EndDate, TenantId, createdBy)
        VALUES (@T2_Yr, 1, N'Odd Semester (Sem 1)', '2026-07-15', '2026-12-20', @T2, N'seed'),
               (@T2_Yr, 2, N'Even Semester (Sem 2)', '2027-01-10', '2027-06-15', @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE TenantId = @T2 AND Code = N'SPPU-CBCS' AND isDeleted = 0)
        INSERT INTO CMS.GradeSchemes (Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent, MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, TenantId, createdBy)
        VALUES (N'SPPU-CBCS', N'Pune University CBCS Grading', N'NEP-2024', 40.00, 40.00, 40.00, 1, @T2_Yr, @T2, N'seed');

    DECLARE @T2_Gs INT = (SELECT TOP 1 GradeSchemeId FROM CMS.GradeSchemes WHERE TenantId = @T2 AND Code = N'SPPU-CBCS' AND isDeleted = 0);
    IF @T2_Gs IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.GradeSchemeDetails WHERE TenantId = @T2 AND GradeSchemeId = @T2_Gs AND isDeleted = 0)
        INSERT INTO CMS.GradeSchemeDetails (GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, Description, TenantId, createdBy)
        VALUES (@T2_Gs, N'O', 90.00, 100.00, 10.00, 1, N'Outstanding', @T2, N'seed'),
               (@T2_Gs, N'A+', 80.00, 89.99, 9.00, 1, N'Excellent', @T2, N'seed'),
               (@T2_Gs, N'A', 70.00, 79.99, 8.00, 1, N'Very Good', @T2, N'seed'),
               (@T2_Gs, N'B+', 60.00, 69.99, 7.00, 1, N'Good', @T2, N'seed'),
               (@T2_Gs, N'B', 50.00, 59.99, 6.00, 1, N'Above Average', @T2, N'seed'),
               (@T2_Gs, N'P', 40.00, 49.99, 4.00, 1, N'Pass', @T2, N'seed'),
               (@T2_Gs, N'F', 0.00, 39.99, 0.00, 0, N'Fail', @T2, N'seed');

    -- Departments & Programs
    IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE TenantId = @T2 AND Code = N'CSE' AND isDeleted = 0)
        INSERT INTO CMS.Departments (Code, Name, TenantId, createdBy) VALUES (N'CSE', N'Computer Science & Engineering', @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE TenantId = @T2 AND Code = N'ENTC' AND isDeleted = 0)
        INSERT INTO CMS.Departments (Code, Name, TenantId, createdBy) VALUES (N'ENTC', N'Electronics & Telecommunication', @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE TenantId = @T2 AND Code = N'MECH' AND isDeleted = 0)
        INSERT INTO CMS.Departments (Code, Name, TenantId, createdBy) VALUES (N'MECH', N'Mechanical Engineering', @T2, N'seed');

    DECLARE @T2_DeptCse INT = (SELECT DepartmentId FROM CMS.Departments WHERE TenantId = @T2 AND Code = N'CSE' AND isDeleted = 0);
    DECLARE @T2_DeptEc INT = (SELECT DepartmentId FROM CMS.Departments WHERE TenantId = @T2 AND Code = N'ENTC' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE TenantId = @T2 AND Code = N'BTECH-CS' AND isDeleted = 0)
        INSERT INTO CMS.Programs (DepartmentId, Code, Name, Level, DurationSemesters, GradeSchemeId, TenantId, createdBy)
        VALUES (@T2_DeptCse, N'BTECH-CS', N'B.Tech Computer Engineering', 'UG', 8, @T2_Gs, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE TenantId = @T2 AND Code = N'BTECH-EC' AND isDeleted = 0)
        INSERT INTO CMS.Programs (DepartmentId, Code, Name, Level, DurationSemesters, GradeSchemeId, TenantId, createdBy)
        VALUES (@T2_DeptEc, N'BTECH-EC', N'B.Tech Electronics & Telecomm', 'UG', 8, @T2_Gs, @T2, N'seed');

    DECLARE @T2_PrgCs INT = (SELECT ProgramId FROM CMS.Programs WHERE TenantId = @T2 AND Code = N'BTECH-CS' AND isDeleted = 0);
    DECLARE @T2_PrgEc INT = (SELECT ProgramId FROM CMS.Programs WHERE TenantId = @T2 AND Code = N'BTECH-EC' AND isDeleted = 0);

    -- Courses
    INSERT INTO CMS.Courses (ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, PassMarksPercent, IsElective, TenantId, createdBy)
    SELECT c.ProgramId, 1, c.Code, c.Name, c.Credits, c.CourseType, c.IntM, c.ExtM, 40.00, 0, @T2, N'seed'
    FROM (VALUES
        (@T2_PrgCs, N'MIT-CS101', N'Problem Solving & C Programming', 4.0, 'Theory', 30.00, 70.00),
        (@T2_PrgCs, N'MIT-CS102', N'Discrete Mathematical Structures', 4.0, 'Theory', 30.00, 70.00),
        (@T2_PrgCs, N'MIT-CS103', N'Digital Logic Design', 3.0, 'Theory', 30.00, 70.00),
        (@T2_PrgCs, N'MIT-CS104L', N'Programming Practice Lab', 2.0, 'Lab', 50.00, 50.00),
        (@T2_PrgEc, N'MIT-EC101', N'Basic Electronics Engineering', 4.0, 'Theory', 30.00, 70.00),
        (@T2_PrgEc, N'MIT-EC102', N'Signals & Linear Systems', 4.0, 'Theory', 30.00, 70.00)
    ) c(ProgramId, Code, Name, Credits, CourseType, IntM, ExtM)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Courses cr WHERE cr.TenantId = @T2 AND cr.Code = c.Code AND cr.isDeleted = 0);

    DECLARE @T2_Cs101 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T2 AND Code = N'MIT-CS101' AND isDeleted = 0);
    DECLARE @T2_Cs102 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T2 AND Code = N'MIT-CS102' AND isDeleted = 0);
    DECLARE @T2_Cs103 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T2 AND Code = N'MIT-CS103' AND isDeleted = 0);
    DECLARE @T2_Cs104 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T2 AND Code = N'MIT-CS104L' AND isDeleted = 0);
    DECLARE @T2_Ec101 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T2 AND Code = N'MIT-EC101' AND isDeleted = 0);

    -- Sections & Batches & Holidays
    IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
        INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, TenantId, createdBy) VALUES (@T2_PrgCs, @T2_Yr, 1, N'A', 60, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'B' AND isDeleted = 0)
        INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, TenantId, createdBy) VALUES (@T2_PrgCs, @T2_Yr, 1, N'B', 60, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgEc AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
        INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, TenantId, createdBy) VALUES (@T2_PrgEc, @T2_Yr, 1, N'A', 60, @T2, N'seed');

    DECLARE @T2_SecCsA INT = (SELECT SectionId FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0);
    DECLARE @T2_SecCsB INT = (SELECT SectionId FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'B' AND isDeleted = 0);
    DECLARE @T2_SecEcA INT = (SELECT SectionId FROM CMS.Sections WHERE TenantId = @T2 AND ProgramId = @T2_PrgEc AND AcademicYearId = @T2_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AdmissionYear = 2026 AND isDeleted = 0)
        INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, TenantId, createdBy) VALUES (@T2_PrgCs, 2026, N'2026-30 BTech CS', @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE TenantId = @T2 AND ProgramId = @T2_PrgEc AND AdmissionYear = 2026 AND isDeleted = 0)
        INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, TenantId, createdBy) VALUES (@T2_PrgEc, 2026, N'2026-30 BTech EC', @T2, N'seed');

    DECLARE @T2_BatchCs INT = (SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND isDeleted = 0);
    DECLARE @T2_BatchEc INT = (SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @T2 AND ProgramId = @T2_PrgEc AND isDeleted = 0);

    INSERT INTO CMS.Holidays (AcademicYearId, HolidayDate, Title, TenantId, createdBy)
    SELECT @T2_Yr, h.Dt, h.Title, @T2, N'seed'
    FROM (VALUES ('2026-08-15', N'Independence Day'), ('2026-09-14', N'Ganesh Chaturthi'), ('2027-01-26', N'Republic Day')) h(Dt, Title)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Holidays hl WHERE hl.TenantId = @T2 AND hl.AcademicYearId = @T2_Yr AND hl.HolidayDate = h.Dt AND hl.isDeleted = 0);

    -- Employees (8 staff/faculty)
    INSERT INTO CMS.Employees (EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender, DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status, TenantId, createdBy)
    SELECT e.Code, e.Fn, e.Ln, e.Email, e.Mob, e.Dob, e.Gen, e.DeptId, e.Desig, e.JoinDt, e.Exp, e.EType, 'Active', @T2, N'seed'
    FROM (VALUES
        (N'MIT-EMP-001', N'Dr. Pradip', N'Deshmukh', N'hod.cse@mitpune.edu.in', N'9822011101', '1977-05-14', 'Male', @T2_DeptCse, N'Professor & HOD CSE', '2015-06-15', 16.5, 'Teaching'),
        (N'MIT-EMP-002', N'Prof. Rohan', N'Joshi', N'fac.arjun@mitpune.edu.in', N'9822011102', '1989-03-22', 'Male', @T2_DeptCse, N'Assistant Professor', '2020-07-01', 6.5, 'Teaching'),
        (N'MIT-EMP-003', N'Dr. Snehal', N'Kulkarni', N'hod.entc@mitpune.edu.in', N'9822011103', '1981-11-08', 'Female', @T2_DeptEc, N'Associate Professor', '2018-08-01', 12.0, 'Teaching'),
        (N'MIT-EMP-004', N'Neha', N'Patil', N'acc.neha@mitpune.edu.in', N'9822011104', '1990-02-19', 'Female', @T2_DeptCse, N'Senior Accounts Officer', '2019-04-01', 7.0, 'NonTeaching'),
        (N'MIT-EMP-005', N'Karan', N'Gokhale', N'lib.karan@mitpune.edu.in', N'9822011105', '1986-08-12', 'Male', @T2_DeptCse, N'Chief Librarian', '2017-01-10', 10.0, 'NonTeaching'),
        (N'MIT-EMP-006', N'Ravi', N'Shinde', N'warden.ravi@mitpune.edu.in', N'9822011106', '1984-12-03', 'Male', @T2_DeptCse, N'Campus Warden & Fleet Head', '2018-05-01', 9.0, 'NonTeaching')
    ) e(Code, Fn, Ln, Email, Mob, Dob, Gen, DeptId, Desig, JoinDt, Exp, EType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Employees em WHERE em.TenantId = @T2 AND em.EmployeeCode = e.Code AND em.isDeleted = 0);

    DECLARE @T2_EmpHod INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-001' AND isDeleted = 0);
    DECLARE @T2_EmpFac INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-002' AND isDeleted = 0);
    DECLARE @T2_EmpEc  INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-003' AND isDeleted = 0);
    DECLARE @T2_EmpAcc INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-004' AND isDeleted = 0);
    DECLARE @T2_EmpLib INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-005' AND isDeleted = 0);
    DECLARE @T2_EmpWrd INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T2 AND EmployeeCode = N'MIT-EMP-006' AND isDeleted = 0);

    UPDATE CMS.Departments SET HodEmployeeId = @T2_EmpHod WHERE TenantId = @T2 AND DepartmentId = @T2_DeptCse AND HodEmployeeId IS NULL;
    UPDATE CMS.Departments SET HodEmployeeId = @T2_EmpEc  WHERE TenantId = @T2 AND DepartmentId = @T2_DeptEc  AND HodEmployeeId IS NULL;

    -- Qualifications & LeaveTypes & Balances
    IF NOT EXISTS (SELECT 1 FROM CMS.LeaveTypes WHERE TenantId = @T2 AND Code = N'CL' AND isDeleted = 0)
        INSERT INTO CMS.LeaveTypes (Code, Name, AnnualQuota, TenantId, createdBy)
        VALUES (N'CL', N'Casual Leave', 12.0, @T2, N'seed'), (N'SL', N'Sick Leave', 10.0, @T2, N'seed'), (N'EL', N'Earned Leave', 15.0, @T2, N'seed');
    DECLARE @T2_LtCl INT = (SELECT LeaveTypeId FROM CMS.LeaveTypes WHERE TenantId = @T2 AND Code = N'CL' AND isDeleted = 0);
    DECLARE @T2_LtSl INT = (SELECT LeaveTypeId FROM CMS.LeaveTypes WHERE TenantId = @T2 AND Code = N'SL' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.LeaveBalances WHERE TenantId = @T2 AND EmployeeId = @T2_EmpFac AND LeaveTypeId = @T2_LtCl AND AcademicYearId = @T2_Yr AND isDeleted = 0)
        INSERT INTO CMS.LeaveBalances (EmployeeId, LeaveTypeId, AcademicYearId, Balance, TenantId, createdBy)
        VALUES (@T2_EmpFac, @T2_LtCl, @T2_Yr, 10.0, @T2, N'seed'),
               (@T2_EmpFac, @T2_LtSl, @T2_Yr, 10.0, @T2, N'seed'),
               (@T2_EmpHod, @T2_LtCl, @T2_Yr, 12.0, @T2, N'seed');

    -- All 11 DevQuickRoles Users (Password = Cms@12345, TwoFactorEnabled = 0)
    INSERT INTO CMS.Users (UserName, Email, PasswordHash, MustChangePassword, FailedAttempts, IsActive, TwoFactorEnabled, SecurityStamp, LinkedEntityType, LinkedEntityId, TenantId, createdBy)
    SELECT u.Un, u.Email, @T2_PassHash, 0, 0, 1, 0, NEWID(), u.LType, u.LId, @T2, N'seed'
    FROM (VALUES
        (N'admin',       N'admin@mitpune.edu.in',       CAST(NULL AS VARCHAR(20)), CAST(NULL AS INT)),
        (N'principal',   N'principal@mitpune.edu.in',   NULL, NULL),
        (N'registrar',   N'registrar@mitpune.edu.in',   NULL, NULL),
        (N'hod.cse',     N'hod.cse@mitpune.edu.in',     'Employee', @T2_EmpHod),
        (N'fac.arjun',   N'fac.arjun@mitpune.edu.in',   'Employee', @T2_EmpFac),
        (N'exam.ctrl',   N'exam.ctrl@mitpune.edu.in',   NULL, NULL),
        (N'acc.neha',    N'acc.neha@mitpune.edu.in',    'Employee', @T2_EmpAcc),
        (N'lib.karan',   N'lib.karan@mitpune.edu.in',   'Employee', @T2_EmpLib),
        (N'warden.ravi', N'warden.ravi@mitpune.edu.in', 'Employee', @T2_EmpWrd),
        (N'stu.ananya',  N'stu.ananya@mitpune.edu.in',  NULL, NULL),
        (N'par.rajesh',  N'par.rajesh@mitpune.edu.in',  NULL, NULL)
    ) u(Un, Email, LType, LId)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Users us WHERE us.TenantId = @T2 AND us.UserName = u.Un AND us.isDeleted = 0);

    INSERT INTO CMS.UserRoles (UserId, RoleId, TenantId, createdBy)
    SELECT us.UserId, rl.RoleId, @T2, N'seed'
    FROM (VALUES
        (N'admin', 'SA'), (N'principal', 'MG'), (N'registrar', 'RG'), (N'hod.cse', 'HOD'),
        (N'fac.arjun', 'FAC'), (N'exam.ctrl', 'EXC'), (N'acc.neha', 'ACC'), (N'lib.karan', 'LIB'),
        (N'warden.ravi', 'WRD'), (N'stu.ananya', 'STU'), (N'par.rajesh', 'PAR')
    ) m(Un, RCode)
    JOIN CMS.Users us ON us.TenantId = @T2 AND us.UserName = m.Un AND us.isDeleted = 0
    JOIN CMS.Roles rl ON rl.TenantId = @T2 AND rl.RoleCode = m.RCode AND rl.isDeleted = 0
    WHERE NOT EXISTS (SELECT 1 FROM CMS.UserRoles ur WHERE ur.TenantId = @T2 AND ur.UserId = us.UserId AND ur.RoleId = rl.RoleId AND ur.isDeleted = 0);

    DECLARE @T2_AdminUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'admin' AND isDeleted = 0);
    DECLARE @T2_HodUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'hod.cse' AND isDeleted = 0);
    DECLARE @T2_FacUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'fac.arjun' AND isDeleted = 0);
    DECLARE @T2_ExcUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'exam.ctrl' AND isDeleted = 0);
    DECLARE @T2_AccUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'acc.neha' AND isDeleted = 0);
    DECLARE @T2_StuUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'stu.ananya' AND isDeleted = 0);
    DECLARE @T2_ParUid   INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T2 AND UserName = N'par.rajesh' AND isDeleted = 0);

    -- Leave Application
    IF NOT EXISTS (SELECT 1 FROM CMS.LeaveApplications WHERE TenantId = @T2 AND EmployeeId = @T2_EmpFac AND isDeleted = 0)
        INSERT INTO CMS.LeaveApplications (EmployeeId, LeaveTypeId, FromDate, ToDate, Days, Reason, Status, TenantId, createdBy)
        VALUES (@T2_EmpFac, @T2_LtCl, '2026-12-18', '2026-12-19', 2.0, N'Attending IEEE Pune Section Conference', 'Pending', @T2, N'seed');

    -- Periods, Rooms, SubjectAllocations & TimetableEntries
    INSERT INTO CMS.Periods (PeriodNo, StartTime, EndTime, IsBreak, TenantId, createdBy)
    SELECT p.No, p.St, p.Et, p.Br, @T2, N'seed'
    FROM (VALUES (1,'09:00','10:00',0),(2,'10:00','11:00',0),(3,'11:00','11:15',1),(4,'11:15','12:15',0),(5,'12:15','13:15',0)) p(No, St, Et, Br)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Periods pr WHERE pr.TenantId = @T2 AND pr.PeriodNo = p.No AND pr.isDeleted = 0);

    INSERT INTO CMS.Rooms (Code, Name, Capacity, RoomType, TenantId, createdBy)
    SELECT r.Code, r.Name, r.Cap, r.RType, @T2, N'seed'
    FROM (VALUES (N'MIT-LH1', N'Dnyaneshwar Hall 101', 70, 'Class'), (N'MIT-LH2', N'Dnyaneshwar Hall 102', 70, 'Class'), (N'MIT-LAB1', N'Turing Computing Lab', 40, 'Lab')) r(Code, Name, Cap, RType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Rooms rm WHERE rm.TenantId = @T2 AND rm.Code = r.Code AND rm.isDeleted = 0);

    DECLARE @T2_P1 INT = (SELECT PeriodId FROM CMS.Periods WHERE TenantId = @T2 AND PeriodNo = 1 AND isDeleted = 0);
    DECLARE @T2_P2 INT = (SELECT PeriodId FROM CMS.Periods WHERE TenantId = @T2 AND PeriodNo = 2 AND isDeleted = 0);
    DECLARE @T2_P4 INT = (SELECT PeriodId FROM CMS.Periods WHERE TenantId = @T2 AND PeriodNo = 4 AND isDeleted = 0);
    DECLARE @T2_Rm1 INT = (SELECT RoomId FROM CMS.Rooms WHERE TenantId = @T2 AND Code = N'MIT-LH1' AND isDeleted = 0);
    DECLARE @T2_Rm2 INT = (SELECT RoomId FROM CMS.Rooms WHERE TenantId = @T2 AND Code = N'MIT-LH2' AND isDeleted = 0);
    DECLARE @T2_Lab1 INT = (SELECT RoomId FROM CMS.Rooms WHERE TenantId = @T2 AND Code = N'MIT-LAB1' AND isDeleted = 0);

    INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, TenantId, createdBy)
    SELECT sa.EmpId, sa.CId, sa.SecId, @T2_Yr, sa.Hrs, @T2, N'seed'
    FROM (VALUES
        (@T2_EmpFac, @T2_Cs101, @T2_SecCsA, 4),
        (@T2_EmpHod, @T2_Cs102, @T2_SecCsA, 4),
        (@T2_EmpFac, @T2_Cs104, @T2_SecCsA, 2),
        (@T2_EmpFac, @T2_Cs101, @T2_SecCsB, 4),
        (@T2_EmpEc,  @T2_Ec101, @T2_SecEcA, 4)
    ) sa(EmpId, CId, SecId, Hrs)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations x WHERE x.TenantId = @T2 AND x.CourseId = sa.CId AND x.SectionId = sa.SecId AND x.AcademicYearId = @T2_Yr AND x.EmployeeId = sa.EmpId AND x.isDeleted = 0);

    INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, DayOfWeek, PeriodId, CourseId, EmployeeId, RoomId, TenantId, createdBy)
    SELECT @T2_Yr, tt.SecId, tt.Dow, tt.PId, tt.CId, tt.EmpId, tt.RmId, @T2, N'seed'
    FROM (VALUES
        (@T2_SecCsA, 1, @T2_P1, @T2_Cs101, @T2_EmpFac, @T2_Rm1),
        (@T2_SecCsA, 1, @T2_P2, @T2_Cs102, @T2_EmpHod, @T2_Rm1),
        (@T2_SecCsA, 2, @T2_P4, @T2_Cs104, @T2_EmpFac, @T2_Lab1),
        (@T2_SecCsB, 2, @T2_P1, @T2_Cs101, @T2_EmpFac, @T2_Rm2),
        (@T2_SecEcA, 1, @T2_P1, @T2_Ec101, @T2_EmpEc,  @T2_Rm2)
    ) tt(SecId, Dow, PId, CId, EmpId, RmId)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries x WHERE x.TenantId = @T2 AND x.AcademicYearId = @T2_Yr AND x.SectionId = tt.SecId AND x.DayOfWeek = tt.Dow AND x.PeriodId = tt.PId AND x.isDeleted = 0);

    -- Quotas, Admissions & Merit List
    INSERT INTO CMS.Quotas (ProgramId, AcademicYearId, Category, Seats, TenantId, createdBy)
    SELECT @T2_PrgCs, @T2_Yr, q.Cat, q.Seats, @T2, N'seed'
    FROM (VALUES ('General', 60), ('OBC', 30), ('SC', 15)) q(Cat, Seats)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Quotas x WHERE x.TenantId = @T2 AND x.ProgramId = @T2_PrgCs AND x.AcademicYearId = @T2_Yr AND x.Category = q.Cat AND x.isDeleted = 0);

    INSERT INTO CMS.Applications (ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender, Email, Mobile, Category, GuardianName, GuardianMobile, Address, PreviousMarksPercent, EntranceScore, SourceChannel, Status, ConsentGivenOn, SubmittedOn, TenantId, createdBy)
    SELECT a.AppNo, @T2_Yr, a.PrgId, a.Fn, a.Ln, a.Dob, a.Gen, a.Email, a.Mob, 'General', a.GName, a.GMob, N'Kothrud, Pune - 411038', a.Marks, a.Ent, 'Online', a.Status, SYSUTCDATETIME(), SYSUTCDATETIME(), @T2, N'seed'
    FROM (VALUES
        (N'MITAPP26-001', @T2_PrgCs, N'Ananya', N'Kulkarni', '2008-03-15', 'Female', N'ananya.k@mitpune.edu.in', N'9822100001', N'Rajesh Kulkarni', N'9822000001', 94.50, 96.20, 'Admitted'),
        (N'MITAPP26-002', @T2_PrgCs, N'Aditya', N'Pawar',    '2008-06-11', 'Male',   N'aditya.p@mitpune.edu.in', N'9822100002', N'Suresh Pawar',    N'9822000002', 91.20, 93.40, 'Admitted'),
        (N'MITAPP26-003', @T2_PrgCs, N'Tanvi',  N'Jadhav',   '2008-09-02', 'Female', N'tanvi.j@mitpune.edu.in',  N'9822100003', N'Prakash Jadhav',  N'9822000003', 88.40, 89.50, 'Shortlisted'),
        (N'MITAPP26-004', @T2_PrgEc, N'Omkar',  N'Bhosale',  '2008-01-25', 'Male',   N'omkar.b@mitpune.edu.in',  N'9822100004', N'Vilas Bhosale',   N'9822000004', 86.00, 84.10, 'Verified'),
        (N'MITAPP26-005', @T2_PrgCs, N'Rhea',   N'Sawant',   '2008-07-19', 'Female', N'rhea.s@mitpune.edu.in',   N'9822100005', N'Milind Sawant',   N'9822000005', 85.25, 82.00, 'Submitted')
    ) a(AppNo, PrgId, Fn, Ln, Dob, Gen, Email, Mob, GName, GMob, Marks, Ent, Status)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Applications ap WHERE ap.TenantId = @T2 AND ap.ApplicationNo = a.AppNo AND ap.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.MeritLists WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND isDeleted = 0)
        INSERT INTO CMS.MeritLists (ProgramId, AcademicYearId, CriteriaJson, Status, TenantId, createdBy)
        VALUES (@T2_PrgCs, @T2_Yr, N'{"weightPreviousMarks":0.4,"weightEntrance":0.6,"round":1}', 'Published', @T2, N'seed');

    DECLARE @T2_Ml INT = (SELECT TOP 1 MeritListId FROM CMS.MeritLists WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND isDeleted = 0);
    DECLARE @T2_App1 INT = (SELECT ApplicationId FROM CMS.Applications WHERE TenantId = @T2 AND ApplicationNo = N'MITAPP26-001' AND isDeleted = 0);
    DECLARE @T2_App2 INT = (SELECT ApplicationId FROM CMS.Applications WHERE TenantId = @T2 AND ApplicationNo = N'MITAPP26-002' AND isDeleted = 0);
    DECLARE @T2_App3 INT = (SELECT ApplicationId FROM CMS.Applications WHERE TenantId = @T2 AND ApplicationNo = N'MITAPP26-003' AND isDeleted = 0);
    IF @T2_Ml IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.MeritListItems WHERE TenantId = @T2 AND MeritListId = @T2_Ml AND isDeleted = 0)
        INSERT INTO CMS.MeritListItems (MeritListId, ApplicationId, [Rank], Score, Category, QuotaType, TenantId, createdBy)
        VALUES (@T2_Ml, @T2_App1, 1, 95.52, 'General', 'Merit', @T2, N'seed'),
               (@T2_Ml, @T2_App2, 2, 92.52, 'General', 'Merit', @T2, N'seed'),
               (@T2_Ml, @T2_App3, 3, 89.06, 'General', 'Merit', @T2, N'seed');

    -- Students (10 Students across CSE A, CSE B, ENTC A) + Guardians + Enrollments
    INSERT INTO CMS.Students (EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address, ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, AdmissionDate, ConsentGivenOn, TenantId, createdBy)
    SELECT s.Enr, s.Roll, s.Fn, s.Ln, s.Dob, s.Gen, s.Email, s.Mob, N'Pune, Maharashtra', s.Prg, s.Bat, s.Sec, 1, 'Active', '2026-08-01', SYSUTCDATETIME(), @T2, N'seed'
    FROM (VALUES
        (N'26MIT001', N'CS-A-01', N'Ananya',   N'Kulkarni', '2008-03-15', 'Female', N'ananya.k@mitpune.edu.in',  N'9822100001', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT002', N'CS-A-02', N'Aditya',   N'Pawar',    '2008-06-11', 'Male',   N'aditya.p@mitpune.edu.in',  N'9822100002', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT003', N'CS-A-03', N'Siddhant', N'More',     '2008-04-09', 'Male',   N'siddhant.m@mitpune.edu.in',N'9822100013', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT004', N'CS-A-04', N'Isha',     N'Kamat',    '2008-08-22', 'Female', N'isha.k@mitpune.edu.in',    N'9822100014', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT005', N'CS-A-05', N'Pranav',   N'Gadgil',   '2008-02-14', 'Male',   N'pranav.g@mitpune.edu.in',  N'9822100015', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT006', N'CS-A-06', N'Neha',     N'Chavan',   '2008-11-30', 'Female', N'neha.c@mitpune.edu.in',    N'9822100016', @T2_PrgCs, @T2_BatchCs, @T2_SecCsA),
        (N'26MIT007', N'CS-B-01', N'Atharva',  N'Khedkar',  '2008-05-18', 'Male',   N'atharva.k@mitpune.edu.in', N'9822100017', @T2_PrgCs, @T2_BatchCs, @T2_SecCsB),
        (N'26MIT008', N'CS-B-02', N'Sayali',   N'Ranade',   '2008-10-04', 'Female', N'sayali.r@mitpune.edu.in',  N'9822100018', @T2_PrgCs, @T2_BatchCs, @T2_SecCsB),
        (N'26MIT009', N'EC-A-01', N'Kunal',    N'Wagh',     '2008-07-07', 'Male',   N'kunal.w@mitpune.edu.in',   N'9822100019', @T2_PrgEc, @T2_BatchEc, @T2_SecEcA),
        (N'26MIT010', N'EC-A-02', N'Vaishnavi',N'Dixit',    '2008-12-12', 'Female', N'vaishnavi.d@mitpune.edu.in',N'9822100020', @T2_PrgEc, @T2_BatchEc, @T2_SecEcA)
    ) s(Enr, Roll, Fn, Ln, Dob, Gen, Email, Mob, Prg, Bat, Sec)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Students st WHERE st.TenantId = @T2 AND st.EnrolmentNo = s.Enr AND st.isDeleted = 0);

    DECLARE @T2_S1 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T2 AND EnrolmentNo = N'26MIT001' AND isDeleted = 0);
    DECLARE @T2_S2 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T2 AND EnrolmentNo = N'26MIT002' AND isDeleted = 0);
    DECLARE @T2_S3 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T2 AND EnrolmentNo = N'26MIT003' AND isDeleted = 0);
    DECLARE @T2_S4 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T2 AND EnrolmentNo = N'26MIT004' AND isDeleted = 0);
    DECLARE @T2_S5 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T2 AND EnrolmentNo = N'26MIT005' AND isDeleted = 0);

    -- Link stu.ananya to student 1
    UPDATE CMS.Users SET LinkedEntityType = 'Student', LinkedEntityId = @T2_S1 WHERE TenantId = @T2 AND UserId = @T2_StuUid AND LinkedEntityId IS NULL;

    -- Guardian + link par.rajesh
    IF NOT EXISTS (SELECT 1 FROM CMS.Guardians WHERE TenantId = @T2 AND Mobile = N'9822000001' AND isDeleted = 0)
        INSERT INTO CMS.Guardians (Name, Relation, Mobile, Email, Occupation, UserId, TenantId, createdBy)
        VALUES (N'Rajesh Kulkarni', 'Father', N'9822000001', N'par.rajesh@mitpune.edu.in', N'Civil Engineer', @T2_ParUid, @T2, N'seed');
    DECLARE @T2_G1 INT = (SELECT TOP 1 GuardianId FROM CMS.Guardians WHERE TenantId = @T2 AND Mobile = N'9822000001' AND isDeleted = 0);
    UPDATE CMS.Users SET LinkedEntityType = 'Guardian', LinkedEntityId = @T2_G1 WHERE TenantId = @T2 AND UserId = @T2_ParUid AND LinkedEntityId IS NULL;
    IF @T2_G1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.StudentGuardians WHERE TenantId = @T2 AND StudentId = @T2_S1 AND GuardianId = @T2_G1 AND isDeleted = 0)
        INSERT INTO CMS.StudentGuardians (StudentId, GuardianId, IsPrimary, TenantId, createdBy) VALUES (@T2_S1, @T2_G1, 1, @T2, N'seed');

    INSERT INTO CMS.StudentEnrollments (StudentId, AcademicYearId, SemesterNo, SectionId, Status, TenantId, createdBy)
    SELECT s.StudentId, @T2_Yr, 1, s.SectionId, 'Enrolled', @T2, N'seed'
    FROM CMS.Students s
    WHERE s.TenantId = @T2 AND s.isDeleted = 0 AND s.SectionId IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM CMS.StudentEnrollments se WHERE se.TenantId = @T2 AND se.StudentId = s.StudentId AND se.AcademicYearId = @T2_Yr AND se.SemesterNo = 1 AND se.isDeleted = 0);

    -- Attendance Sessions (5 sessions so shortage <75% shows up!)
    DECLARE @T2_Tt1 INT = (SELECT TOP 1 EntryId FROM CMS.TimetableEntries WHERE TenantId = @T2 AND SectionId = @T2_SecCsA AND CourseId = @T2_Cs101 AND isDeleted = 0);
    INSERT INTO CMS.AttendanceSessions (AcademicYearId, SectionId, CourseId, EmployeeId, PeriodId, SessionDate, TimetableEntryId, IsLocked, TenantId, createdBy)
    SELECT @T2_Yr, @T2_SecCsA, @T2_Cs101, @T2_EmpFac, @T2_P1, d.Dt, @T2_Tt1, 0, @T2, N'seed'
    FROM (VALUES ('2026-11-02'),('2026-11-03'),('2026-11-04'),('2026-11-05')) d(Dt)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.AttendanceSessions x WHERE x.TenantId = @T2 AND x.SectionId = @T2_SecCsA AND x.CourseId = @T2_Cs101 AND x.PeriodId = @T2_P1 AND x.SessionDate = d.Dt AND x.isDeleted = 0);

    INSERT INTO CMS.AttendanceDetails (SessionId, StudentId, Status, Remarks, TenantId, createdBy)
    SELECT sess.SessionId, st.StudentId,
           CASE WHEN st.StudentId IN (@T2_S3, @T2_S5) AND sess.SessionDate IN ('2026-11-03','2026-11-04','2026-11-05') THEN 'A' ELSE 'P' END,
           NULL, @T2, N'seed'
    FROM CMS.AttendanceSessions sess
    JOIN CMS.Students st ON st.TenantId = @T2 AND st.SectionId = @T2_SecCsA AND st.isDeleted = 0
    WHERE sess.TenantId = @T2 AND sess.SectionId = @T2_SecCsA AND sess.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails ad WHERE ad.TenantId = @T2 AND ad.SessionId = sess.SessionId AND ad.StudentId = st.StudentId AND ad.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceAlerts WHERE TenantId = @T2 AND StudentId = @T2_S3 AND CourseId = @T2_Cs101 AND isDeleted = 0)
        INSERT INTO CMS.AttendanceAlerts (StudentId, CourseId, RecordedPercent, ThresholdPercent, TenantId, createdBy)
        VALUES (@T2_S3, @T2_Cs101, 25.00, 75.00, @T2, N'seed'), (@T2_S5, @T2_Cs101, 50.00, 75.00, @T2, N'seed');

    -- Exams, Schedules, Marks, Results, Revaluations, HallTickets
    IF NOT EXISTS (SELECT 1 FROM CMS.ExamTypes WHERE TenantId = @T2 AND Name = N'In-Sem Exam' AND isDeleted = 0)
        INSERT INTO CMS.ExamTypes (Name, Category, WeightagePercent, TenantId, createdBy) VALUES (N'In-Sem Exam', 'Internal', 30.00, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.ExamTypes WHERE TenantId = @T2 AND Name = N'End-Sem Exam' AND isDeleted = 0)
        INSERT INTO CMS.ExamTypes (Name, Category, WeightagePercent, TenantId, createdBy) VALUES (N'End-Sem Exam', 'SemesterEnd', 70.00, @T2, N'seed');

    DECLARE @T2_EtInt INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T2 AND Category = 'Internal' AND isDeleted = 0);
    DECLARE @T2_EtEse INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T2 AND Category = 'SemesterEnd' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Exams WHERE TenantId = @T2 AND Name = N'BTech CS Sem 1 In-Sem Oct 2026' AND isDeleted = 0)
        INSERT INTO CMS.Exams (AcademicYearId, SemesterNo, ProgramId, Name, Status, TenantId, createdBy) VALUES (@T2_Yr, 1, @T2_PrgCs, N'BTech CS Sem 1 In-Sem Oct 2026', 'Published', @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Exams WHERE TenantId = @T2 AND Name = N'BTech CS Sem 1 End-Sem Dec 2026' AND isDeleted = 0)
        INSERT INTO CMS.Exams (AcademicYearId, SemesterNo, ProgramId, Name, Status, TenantId, createdBy) VALUES (@T2_Yr, 1, @T2_PrgCs, N'BTech CS Sem 1 End-Sem Dec 2026', 'MarksOpen', @T2, N'seed');

    DECLARE @T2_ExmPub INT = (SELECT ExamId FROM CMS.Exams WHERE TenantId = @T2 AND Name = N'BTech CS Sem 1 In-Sem Oct 2026' AND isDeleted = 0);
    DECLARE @T2_ExmOpen INT = (SELECT ExamId FROM CMS.Exams WHERE TenantId = @T2 AND Name = N'BTech CS Sem 1 End-Sem Dec 2026' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND CourseId = @T2_Cs101 AND ExamTypeId = @T2_EtInt AND isDeleted = 0)
        INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
        VALUES (@T2_ExmPub, @T2_Cs101, @T2_EtInt, '2026-10-12', '10:00', '11:30', 30.00, @T2_Rm1, @T2_EmpFac, @T2, N'seed'),
               (@T2_ExmPub, @T2_Cs102, @T2_EtInt, '2026-10-14', '10:00', '11:30', 30.00, @T2_Rm1, @T2_EmpHod, @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T2 AND ExamId = @T2_ExmOpen AND CourseId = @T2_Cs101 AND ExamTypeId = @T2_EtEse AND isDeleted = 0)
        INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
        VALUES (@T2_ExmOpen, @T2_Cs101, @T2_EtEse, '2026-12-18', '10:00', '13:00', 70.00, @T2_Rm1, @T2_EmpFac, @T2, N'seed'),
               (@T2_ExmOpen, @T2_Cs102, @T2_EtEse, '2026-12-20', '10:00', '13:00', 70.00, @T2_Rm1, @T2_EmpHod, @T2, N'seed');

    DECLARE @T2_PubSch1 INT = (SELECT ScheduleId FROM CMS.ExamSchedules WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND CourseId = @T2_Cs101 AND ExamTypeId = @T2_EtInt AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND CourseId = @T2_Cs101 AND ExamTypeId = @T2_EtInt AND StudentId = @T2_S1 AND isDeleted = 0)
        INSERT INTO CMS.Marks (ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn, TenantId, createdBy)
        VALUES (@T2_ExmPub, @T2_Cs101, @T2_EtInt, @T2_PubSch1, @T2_S1, 28.00, 1, @T2_FacUid, SYSUTCDATETIME(), @T2_ExcUid, SYSUTCDATETIME(), @T2, N'seed'),
               (@T2_ExmPub, @T2_Cs101, @T2_EtInt, @T2_PubSch1, @T2_S2, 23.50, 1, @T2_FacUid, SYSUTCDATETIME(), @T2_ExcUid, SYSUTCDATETIME(), @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.Results WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND StudentId = @T2_S1 AND isDeleted = 0)
        INSERT INTO CMS.Results (ExamId, StudentId, TotalMarks, Percentage, Sgpa, Cgpa, ResultStatus, BacklogCount, PublishedOn, TenantId, createdBy)
        VALUES (@T2_ExmPub, @T2_S1, 184.00, 92.00, 9.50, 9.50, 'Pass', 0, SYSUTCDATETIME(), @T2, N'seed');

    DECLARE @T2_Res1 INT = (SELECT TOP 1 ResultId FROM CMS.Results WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND StudentId = @T2_S1 AND isDeleted = 0);
    IF @T2_Res1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.ResultDetails WHERE TenantId = @T2 AND ResultId = @T2_Res1 AND isDeleted = 0)
        INSERT INTO CMS.ResultDetails (ResultId, CourseId, Credits, InternalMarks, ExternalMarks, TotalMarks, Grade, GradePoint, IsPass, TenantId, createdBy)
        VALUES (@T2_Res1, @T2_Cs101, 4.0, 28.00, 64.00, 92.00, N'O', 10.00, 1, @T2, N'seed'),
               (@T2_Res1, @T2_Cs102, 4.0, 27.00, 65.00, 92.00, N'O', 10.00, 1, @T2, N'seed');

    DECLARE @T2_Mk2 BIGINT = (SELECT TOP 1 MarkId FROM CMS.Marks WHERE TenantId = @T2 AND ExamId = @T2_ExmPub AND StudentId = @T2_S2 AND isDeleted = 0);
    IF @T2_Mk2 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Revaluations WHERE TenantId = @T2 AND MarkId = @T2_Mk2 AND isDeleted = 0)
        INSERT INTO CMS.Revaluations (MarkId, RequestedBy, OldMarks, NewMarks, Status, Remarks, TenantId, createdBy)
        VALUES (@T2_Mk2, @T2_StuUid, 23.50, NULL, 'Pending', N'Please review section C descriptive score', @T2, N'seed');

    INSERT INTO CMS.HallTickets (ExamId, StudentId, HallTicketNo, IsEligible, WithheldReason, TenantId, createdBy)
    SELECT @T2_ExmOpen, st.StudentId, CONCAT(N'HT26M-', RIGHT('000' + CAST(st.StudentId AS VARCHAR(10)), 3)), CASE WHEN st.StudentId = @T2_S3 THEN 0 ELSE 1 END, CASE WHEN st.StudentId = @T2_S3 THEN N'Attendance below 75%' ELSE NULL END, @T2, N'seed'
    FROM CMS.Students st
    WHERE st.TenantId = @T2 AND st.ProgramId = @T2_PrgCs AND st.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.HallTickets ht WHERE ht.TenantId = @T2 AND ht.ExamId = @T2_ExmOpen AND ht.StudentId = st.StudentId AND ht.isDeleted = 0);

    -- Fees: FeeHeads, FeeStructures, FeeStructureDetails, LateFeeRules, Concessions, Demands (Pending + Paid), Payments
    INSERT INTO CMS.FeeHeads (Code, Name, HeadType, TenantId, createdBy)
    SELECT fh.Code, fh.Name, fh.HType, @T2, N'seed'
    FROM (VALUES (N'TUITION', N'Annual Tuition Fee', 'Tuition'), (N'EXAM', N'University Exam Fee', 'Exam'), (N'HOSTEL', N'Hostel & Mess Fee', 'Hostel'), (N'TRANSPORT', N'Pune Bus Transport Fee', 'Transport'), (N'LIBRARY-FINE', N'Library Overdue Fine', 'Library')) fh(Code, Name, HType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.FeeHeads x WHERE x.TenantId = @T2 AND x.Code = fh.Code AND x.isDeleted = 0);

    DECLARE @T2_FhTui INT = (SELECT FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @T2 AND Code = N'TUITION' AND isDeleted = 0);
    DECLARE @T2_FhExm INT = (SELECT FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @T2 AND Code = N'EXAM' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructures WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND AcademicYearId = @T2_Yr AND isDeleted = 0)
        INSERT INTO CMS.FeeStructures (ProgramId, AcademicYearId, YearNo, Category, Name, TenantId, createdBy)
        VALUES (@T2_PrgCs, @T2_Yr, 1, N'General', N'BTech CS FY 2026-27 Fee Plan', @T2, N'seed');
    DECLARE @T2_Fs1 INT = (SELECT TOP 1 FeeStructureId FROM CMS.FeeStructures WHERE TenantId = @T2 AND ProgramId = @T2_PrgCs AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructureDetails WHERE TenantId = @T2 AND FeeStructureId = @T2_Fs1 AND isDeleted = 0)
        INSERT INTO CMS.FeeStructureDetails (FeeStructureId, FeeHeadId, Term, Amount, DueDate, TenantId, createdBy)
        VALUES (@T2_Fs1, @T2_FhTui, 1, 95000.00, '2026-08-15', @T2, N'seed'),
               (@T2_Fs1, @T2_FhExm, 1, 3500.00,  '2026-11-30', @T2, N'seed');

    DECLARE @T2_FsdTui INT = (SELECT TOP 1 FeeStructureDetailId FROM CMS.FeeStructureDetails WHERE TenantId = @T2 AND FeeStructureId = @T2_Fs1 AND FeeHeadId = @T2_FhTui AND isDeleted = 0);
    DECLARE @T2_FsdExm INT = (SELECT TOP 1 FeeStructureDetailId FROM CMS.FeeStructureDetails WHERE TenantId = @T2 AND FeeStructureId = @T2_Fs1 AND FeeHeadId = @T2_FhExm AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.LateFeeRules WHERE TenantId = @T2 AND AcademicYearId = @T2_Yr AND isDeleted = 0)
        INSERT INTO CMS.LateFeeRules (AcademicYearId, ProgramId, FeeHeadId, GraceDays, CalculationType, RateValue, MaxCapAmount, IsActive, TenantId, createdBy)
        VALUES (@T2_Yr, @T2_PrgCs, @T2_FhTui, 10, 'FixedPerDay', 50.00, 2500.00, 1, @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.Concessions WHERE TenantId = @T2 AND StudentId = @T2_S1 AND isDeleted = 0)
        INSERT INTO CMS.Concessions (StudentId, FeeHeadId, AcademicYearId, Type, AmountOrPercent, IsPercent, Reason, Status, ApprovedBy, DecisionOn, Remarks, TenantId, createdBy)
        VALUES (@T2_S1, @T2_FhTui, @T2_Yr, 'Scholarship', 20000.00, 0, N'MHT-CET Top Ranker Waiver', 'Approved', @T2_AccUid, SYSUTCDATETIME(), N'Verified percentile 99.4', @T2, N'seed');

    -- Paid Tuition for S1, Pending Tuition for S2..S5, Pending Exam Fee for S1..S4 (ready for Collect!)
    IF NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands WHERE TenantId = @T2 AND StudentId = @T2_S1 AND FeeHeadId = @T2_FhTui AND AcademicYearId = @T2_Yr AND Term = 1 AND isDeleted = 0)
        INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, TenantId, createdBy)
        VALUES (@T2_S1, @T2_FsdTui, @T2_FhTui, @T2_Yr, 1, 'FeeStructure', 95000.00, 20000.00, 0.00, 75000.00, '2026-08-15', 'Paid', @T2, N'seed');

    INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, TenantId, createdBy)
    SELECT st.StudentId, @T2_FsdTui, @T2_FhTui, @T2_Yr, 1, 'FeeStructure', 95000.00, 0.00, 0.00, 0.00, '2026-12-31', 'Pending', @T2, N'seed'
    FROM CMS.Students st
    WHERE st.TenantId = @T2 AND st.StudentId <> @T2_S1 AND st.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands d WHERE d.TenantId = @T2 AND d.StudentId = st.StudentId AND d.FeeHeadId = @T2_FhTui AND d.AcademicYearId = @T2_Yr AND d.Term = 1 AND d.isDeleted = 0);

    INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, TenantId, createdBy)
    SELECT st.StudentId, @T2_FsdExm, @T2_FhExm, @T2_Yr, 1, 'FeeStructure', 3500.00, 0.00, 0.00, 0.00, '2026-12-20', 'Pending', @T2, N'seed'
    FROM CMS.Students st
    WHERE st.TenantId = @T2 AND st.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands d WHERE d.TenantId = @T2 AND d.StudentId = st.StudentId AND d.FeeHeadId = @T2_FhExm AND d.AcademicYearId = @T2_Yr AND d.Term = 1 AND d.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T2 AND ReceiptNo = N'RCP26M-0001' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, GatewayTxnId, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26M-0001', @T2_S1, 'Online', 75000.00, '2026-08-10', N'MIT-PG-9001', 'Success', @T2_AccUid, @T2, N'seed');
        DECLARE @T2_Pay1 BIGINT = SCOPE_IDENTITY();
        DECLARE @T2_DemPaid BIGINT = (SELECT TOP 1 DemandId FROM CMS.StudentFeeDemands WHERE TenantId = @T2 AND StudentId = @T2_S1 AND FeeHeadId = @T2_FhTui AND isDeleted = 0);
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy) VALUES (@T2_Pay1, @T2_DemPaid, 75000.00, @T2, N'seed');
    END

    -- Additional monthly receipts for MITPUNE trend chart
    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T2 AND ReceiptNo = N'RCP26M-0002' AND isDeleted = 0)
    BEGIN
        UPDATE TOP (1) CMS.StudentFeeDemands SET PaidAmount = 3500.00, Status = 'Paid' WHERE TenantId = @T2 AND StudentId = @T2_S2 AND FeeHeadId = @T2_FhExm AND Status = 'Pending' AND isDeleted = 0;
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26M-0002', @T2_S2, 'Online', 3500.00, '2026-09-14', 'Success', @T2_AccUid, @T2, N'seed');
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy)
        SELECT SCOPE_IDENTITY(), DemandId, 3500.00, @T2, N'seed' FROM CMS.StudentFeeDemands WHERE TenantId = @T2 AND StudentId = @T2_S2 AND FeeHeadId = @T2_FhExm AND isDeleted = 0;
    END
    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T2 AND ReceiptNo = N'RCP26M-0003' AND isDeleted = 0)
    BEGIN
        UPDATE TOP (1) CMS.StudentFeeDemands SET PaidAmount = 95000.00, Status = 'Paid' WHERE TenantId = @T2 AND StudentId = @T2_S3 AND FeeHeadId = @T2_FhTui AND Status = 'Pending' AND isDeleted = 0;
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26M-0003', @T2_S3, 'DD', 95000.00, '2026-10-18', 'Success', @T2_AccUid, @T2, N'seed');
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy)
        SELECT SCOPE_IDENTITY(), DemandId, 95000.00, @T2, N'seed' FROM CMS.StudentFeeDemands WHERE TenantId = @T2 AND StudentId = @T2_S3 AND FeeHeadId = @T2_FhTui AND isDeleted = 0;
    END
    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T2 AND ReceiptNo = N'RCP26M-0004' AND isDeleted = 0)
    BEGIN
        UPDATE TOP (1) CMS.StudentFeeDemands SET PaidAmount = 3500.00, Status = 'Paid' WHERE TenantId = @T2 AND StudentId = @T2_S4 AND FeeHeadId = @T2_FhExm AND Status = 'Pending' AND isDeleted = 0;
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26M-0004', @T2_S4, 'Cash', 3500.00, '2026-11-22', 'Success', @T2_AccUid, @T2, N'seed');
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy)
        SELECT SCOPE_IDENTITY(), DemandId, 3500.00, @T2, N'seed' FROM CMS.StudentFeeDemands WHERE TenantId = @T2 AND StudentId = @T2_S4 AND FeeHeadId = @T2_FhExm AND isDeleted = 0;
    END

    -- GROWTH MODULES: Library (Books, Copies, Members, Issues, Reservations)
    INSERT INTO CMS.Books (Isbn, Title, Author, Publisher, Category, Edition, Type, TenantId, createdBy)
    SELECT b.Isbn, b.Title, b.Auth, b.Pub, b.Cat, N'4th Ed', b.BType, @T2, N'seed'
    FROM (VALUES
        (N'9780262046305', N'Introduction to Algorithms', N'Thomas H. Cormen', N'MIT Press', N'Computer Science', 'Book'),
        (N'9780131103627', N'The C Programming Language', N'Kernighan & Ritchie', N'Prentice Hall', N'Programming', 'Book'),
        (N'9780134093413', N'Operating System Concepts', N'Abraham Silberschatz', N'Wiley', N'Systems', 'Book')
    ) b(Isbn, Title, Auth, Pub, Cat, BType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Books bk WHERE bk.TenantId = @T2 AND bk.Isbn = b.Isbn AND bk.isDeleted = 0);

    DECLARE @T2_Bk1 INT = (SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @T2 AND Isbn = N'9780262046305' AND isDeleted = 0);
    DECLARE @T2_Bk2 INT = (SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @T2 AND Isbn = N'9780131103627' AND isDeleted = 0);
    DECLARE @T2_Bk3 INT = (SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @T2 AND Isbn = N'9780134093413' AND isDeleted = 0);

    INSERT INTO CMS.BookCopies (BookId, Barcode, RackLocation, Status, TenantId, createdBy)
    SELECT bc.BkId, bc.Bar, bc.Rack, bc.St, @T2, N'seed'
    FROM (VALUES
        (@T2_Bk1, N'MIT-LIB-1001', N'Rack CS-A1', 'Issued'),
        (@T2_Bk1, N'MIT-LIB-1002', N'Rack CS-A1', 'Available'),
        (@T2_Bk2, N'MIT-LIB-1003', N'Rack CS-B2', 'Available'),
        (@T2_Bk3, N'MIT-LIB-1004', N'Rack CS-C1', 'Issued')
    ) bc(BkId, Bar, Rack, St)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.BookCopies x WHERE x.TenantId = @T2 AND x.Barcode = bc.Bar AND x.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Members WHERE TenantId = @T2 AND MemberType = 'Student' AND StudentId = @T2_S1 AND isDeleted = 0)
        INSERT INTO CMS.Members (MemberType, StudentId, BorrowLimit, TenantId, createdBy) VALUES ('Student', @T2_S1, 4, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Members WHERE TenantId = @T2 AND MemberType = 'Student' AND StudentId = @T2_S2 AND isDeleted = 0)
        INSERT INTO CMS.Members (MemberType, StudentId, BorrowLimit, TenantId, createdBy) VALUES ('Student', @T2_S2, 4, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Members WHERE TenantId = @T2 AND MemberType = 'Faculty' AND EmployeeId = @T2_EmpFac AND isDeleted = 0)
        INSERT INTO CMS.Members (MemberType, EmployeeId, BorrowLimit, TenantId, createdBy) VALUES ('Faculty', @T2_EmpFac, 10, @T2, N'seed');

    DECLARE @T2_Mem1 INT = (SELECT TOP 1 MemberId FROM CMS.Members WHERE TenantId = @T2 AND StudentId = @T2_S1 AND isDeleted = 0);
    DECLARE @T2_Mem2 INT = (SELECT TOP 1 MemberId FROM CMS.Members WHERE TenantId = @T2 AND StudentId = @T2_S2 AND isDeleted = 0);
    DECLARE @T2_Cp1 INT = (SELECT TOP 1 CopyId FROM CMS.BookCopies WHERE TenantId = @T2 AND Barcode = N'MIT-LIB-1001' AND isDeleted = 0);
    DECLARE @T2_Cp4 INT = (SELECT TOP 1 CopyId FROM CMS.BookCopies WHERE TenantId = @T2 AND Barcode = N'MIT-LIB-1004' AND isDeleted = 0);

    IF @T2_Cp1 IS NOT NULL AND @T2_Mem1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Issues WHERE TenantId = @T2 AND CopyId = @T2_Cp1 AND ReturnDate IS NULL AND isDeleted = 0)
        INSERT INTO CMS.Issues (CopyId, MemberId, IssueDate, DueDate, ReturnDate, RenewCount, TenantId, createdBy)
        VALUES (@T2_Cp1, @T2_Mem1, '2026-11-25', '2026-12-16', NULL, 0, @T2, N'seed');
    IF @T2_Cp4 IS NOT NULL AND @T2_Mem2 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Issues WHERE TenantId = @T2 AND CopyId = @T2_Cp4 AND ReturnDate IS NULL AND isDeleted = 0)
        INSERT INTO CMS.Issues (CopyId, MemberId, IssueDate, DueDate, ReturnDate, RenewCount, TenantId, createdBy)
        VALUES (@T2_Cp4, @T2_Mem2, '2026-11-10', '2026-11-24', NULL, 1, @T2, N'seed');

    IF @T2_Bk2 IS NOT NULL AND @T2_Mem2 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.Reservations WHERE TenantId = @T2 AND BookId = @T2_Bk2 AND MemberId = @T2_Mem2 AND isDeleted = 0)
        INSERT INTO CMS.Reservations (BookId, MemberId, Status, TenantId, createdBy) VALUES (@T2_Bk2, @T2_Mem2, 'Active', @T2, N'seed');

    -- GROWTH MODULES: Hostels & Transport
    IF NOT EXISTS (SELECT 1 FROM CMS.Hostels WHERE TenantId = @T2 AND Name = N'Sahyadri Boys Hostel' AND isDeleted = 0)
        INSERT INTO CMS.Hostels (Name, Gender, WardenEmployeeId, TenantId, createdBy) VALUES (N'Sahyadri Boys Hostel', 'Male', @T2_EmpWrd, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Hostels WHERE TenantId = @T2 AND Name = N'Indrayani Girls Hostel' AND isDeleted = 0)
        INSERT INTO CMS.Hostels (Name, Gender, WardenEmployeeId, TenantId, createdBy) VALUES (N'Indrayani Girls Hostel', 'Female', @T2_EmpAcc, @T2, N'seed');

    DECLARE @T2_HstB INT = (SELECT HostelId FROM CMS.Hostels WHERE TenantId = @T2 AND Name = N'Sahyadri Boys Hostel' AND isDeleted = 0);
    DECLARE @T2_HstG INT = (SELECT HostelId FROM CMS.Hostels WHERE TenantId = @T2 AND Name = N'Indrayani Girls Hostel' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.HostelRooms WHERE TenantId = @T2 AND HostelId = @T2_HstB AND Block = N'A' AND RoomNo = N'A-101' AND isDeleted = 0)
        INSERT INTO CMS.HostelRooms (HostelId, Block, RoomNo, BedCapacity, MonthlyFee, TenantId, createdBy) VALUES (@T2_HstB, N'A', N'A-101', 2, 7500.00, @T2, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.HostelRooms WHERE TenantId = @T2 AND HostelId = @T2_HstG AND Block = N'B' AND RoomNo = N'B-201' AND isDeleted = 0)
        INSERT INTO CMS.HostelRooms (HostelId, Block, RoomNo, BedCapacity, MonthlyFee, TenantId, createdBy) VALUES (@T2_HstG, N'B', N'B-201', 2, 7500.00, @T2, N'seed');

    DECLARE @T2_HrB INT = (SELECT RoomId FROM CMS.HostelRooms WHERE TenantId = @T2 AND HostelId = @T2_HstB AND RoomNo = N'A-101' AND isDeleted = 0);
    DECLARE @T2_HrG INT = (SELECT RoomId FROM CMS.HostelRooms WHERE TenantId = @T2 AND HostelId = @T2_HstG AND RoomNo = N'B-201' AND isDeleted = 0);

    IF @T2_S2 IS NOT NULL AND @T2_HrB IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.HostelAllocations WHERE TenantId = @T2 AND StudentId = @T2_S2 AND ToDate IS NULL AND isDeleted = 0)
        INSERT INTO CMS.HostelAllocations (StudentId, RoomId, FromDate, MessCharge, TenantId, createdBy) VALUES (@T2_S2, @T2_HrB, '2026-08-01', 3800.00, @T2, N'seed');
    IF @T2_S4 IS NOT NULL AND @T2_HrG IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.HostelAllocations WHERE TenantId = @T2 AND StudentId = @T2_S4 AND ToDate IS NULL AND isDeleted = 0)
        INSERT INTO CMS.HostelAllocations (StudentId, RoomId, FromDate, MessCharge, TenantId, createdBy) VALUES (@T2_S4, @T2_HrG, '2026-08-01', 3800.00, @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.Routes WHERE TenantId = @T2 AND Name = N'Pune R1 - Shivajinagar to Alandi' AND isDeleted = 0)
        INSERT INTO CMS.Routes (Name, Fare, TenantId, createdBy) VALUES (N'Pune R1 - Shivajinagar to Alandi', 2600.00, @T2, N'seed');
    DECLARE @T2_Rt1 INT = (SELECT TOP 1 RouteId FROM CMS.Routes WHERE TenantId = @T2 AND Name = N'Pune R1 - Shivajinagar to Alandi' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Stops WHERE TenantId = @T2 AND RouteId = @T2_Rt1 AND isDeleted = 0)
        INSERT INTO CMS.Stops (RouteId, Name, Sequence, Fare, TenantId, createdBy)
        VALUES (@T2_Rt1, N'Shivajinagar COEP Chowk', 1, 2600.00, @T2, N'seed'),
               (@T2_Rt1, N'Vishrantwadi Chowk', 2, 2100.00, @T2, N'seed'),
               (@T2_Rt1, N'Dighi Magazine Chowk', 3, 1600.00, @T2, N'seed');
    DECLARE @T2_Stop1 INT = (SELECT TOP 1 StopId FROM CMS.Stops WHERE TenantId = @T2 AND RouteId = @T2_Rt1 AND Sequence = 1 AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Vehicles WHERE TenantId = @T2 AND RegNo = N'MH-12-MIT-4101' AND isDeleted = 0)
        INSERT INTO CMS.Vehicles (RegNo, Capacity, DriverName, DriverMobile, RouteId, TenantId, createdBy)
        VALUES (N'MH-12-MIT-4101', 42, N'Santosh Gaikwad', N'9822990011', @T2_Rt1, @T2, N'seed');

    IF @T2_S1 IS NOT NULL AND @T2_Stop1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.TransportAllocations WHERE TenantId = @T2 AND StudentId = @T2_S1 AND ToDate IS NULL AND isDeleted = 0)
        INSERT INTO CMS.TransportAllocations (StudentId, RouteId, StopId, FromDate, TenantId, createdBy) VALUES (@T2_S1, @T2_Rt1, @T2_Stop1, '2026-08-01', @T2, N'seed');

    -- Notices, Events, Grievances, FeedbackCycles
    IF NOT EXISTS (SELECT 1 FROM CMS.Notices WHERE TenantId = @T2 AND Title = N'SPPU End-Sem Examination Schedule Released' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Notices (Title, Body, PublishOn, Status, TenantId, createdBy)
        VALUES (N'SPPU End-Sem Examination Schedule Released', N'Hall tickets are live for eligible Semester 1 students at MIT Academy of Engineering, Pune.', SYSUTCDATETIME(), 'Published', @T2, N'seed');
        DECLARE @T2_Ntc1 INT = SCOPE_IDENTITY();
        INSERT INTO CMS.NoticeTargets (NoticeId, TargetType, TenantId, createdBy) VALUES (@T2_Ntc1, 'All', @T2, N'seed');
    END

    IF NOT EXISTS (SELECT 1 FROM CMS.Events WHERE TenantId = @T2 AND Title = N'Nakshatra TechFest Pune 2026' AND isDeleted = 0)
        INSERT INTO CMS.Events (Title, Description, StartOn, EndOn, Audience, TenantId, createdBy)
        VALUES (N'Nakshatra TechFest Pune 2026', N'Annual robotics, hackathon, and coding summit at Alandi Campus.', '2026-12-22 09:00', '2026-12-24 18:00', 'All', @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.Grievances WHERE TenantId = @T2 AND TicketNo = N'GRV-MIT-001' AND isDeleted = 0)
        INSERT INTO CMS.Grievances (TicketNo, RaisedByUserId, StudentId, Category, Subject, Description, Priority, Status, AssignedToUserId, TenantId, createdBy)
        VALUES (N'GRV-MIT-001', @T2_StuUid, @T2_S1, 'Hostel', N'Wi-Fi access point upgrade in Block B', N'Signal fluctuates near Room B-201 during evening lab hours.', 'Medium', 'InProgress', @T2_AdminUid, @T2, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.FeedbackCycles WHERE TenantId = @T2 AND AcademicYearId = @T2_Yr AND isDeleted = 0)
        INSERT INTO CMS.FeedbackCycles (AcademicYearId, SemesterNo, Name, StartDate, EndDate, IsActive, QuestionsJson, TenantId, createdBy)
        VALUES (@T2_Yr, 1, N'Sem 1 Academic Feedback 2026-27', '2026-10-01', '2026-12-31', 1, N'[{"q":"Lecture pacing and depth","scale":"1-5"}]', @T2, N'seed');

    COMMIT TRAN;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    THROW;
END CATCH;
GO

/* ============================================================================
   TENANT 3: vidyapeeth (VIDYAPEETH) - Vidyapeeth Degree College - STARTER PLAN
   ============================================================================ */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
BEGIN TRY
    BEGIN TRAN;

    EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

    DECLARE @T3_PlanStarter INT = (SELECT PlanId FROM CMS.Plans WHERE Code = 'STARTER' AND isDeleted = 0);
    DECLARE @T3_PassHash NVARCHAR(200) = N'PBKDF2-SHA256$600000$ma096c7YfxRUaIFyJIWevw==$weO4VeyJ7o+shFr5pK2dPM1zj6F+TXspahBY5dC8KpE=';

    IF NOT EXISTS (SELECT 1 FROM CMS.Tenants WHERE Slug = N'vidyapeeth' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Tenants (Slug, CollegeCode, Name, PlanId, Status, SubscriptionStartsOn, SubscriptionEndsOn, createdBy, logs)
        VALUES (N'vidyapeeth', N'VIDYAPEETH', N'Vidyapeeth Degree College, Bengaluru', @T3_PlanStarter, 'Active', '2026-07-01', '2027-06-30', N'seed', N'Starter tier Bengaluru campus');
    END

    DECLARE @T3 INT = (SELECT TenantId FROM CMS.Tenants WHERE Slug = N'vidyapeeth' AND isDeleted = 0);
    EXEC sys.sp_set_session_context @key = N'TenantId', @value = @T3;

    IF NOT EXISTS (SELECT 1 FROM CMS.TenantSubscriptions WHERE TenantId = @T3 AND Status = 'Active' AND isDeleted = 0)
        INSERT INTO CMS.TenantSubscriptions (TenantId, PlanId, BillingCycle, AmountInr, StartsOn, EndsOn, Status, createdBy)
        VALUES (@T3, @T3_PlanStarter, 'Annual', 99999.00, '2026-07-01', '2027-06-30', 'Active', N'seed');

    -- Sequences
    INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy)
    SELECT @T3, seq.SequenceName, 200, seq.Prefix, N'seed'
    FROM (VALUES ('ApplicationNo', N'VDPAPP26'), ('EnrolmentNo', N'26VDP'), ('HallTicketNo', N'HT26V'), ('ReceiptNo', N'RCP26V')) seq(SequenceName, Prefix)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.TenantSequences ts WHERE ts.TenantId = @T3 AND ts.SequenceName = seq.SequenceName AND ts.isDeleted = 0);

    -- InstitutionProfile
    IF NOT EXISTS (SELECT 1 FROM CMS.InstitutionProfile WHERE TenantId = @T3 AND isDeleted = 0)
        INSERT INTO CMS.InstitutionProfile (Name, Address, LogoPath, Email, Phone, Website, PrimaryColorHex, Settings, TenantId, createdBy)
        VALUES (
            N'Vidyapeeth Degree College, Bengaluru',
            N'18th Cross, Malleshwaram, Bengaluru, Karnataka - 560055',
            N'/images/academixone-icon.png',
            N'office@vidyapeeth.edu.in',
            N'+91-80-23348900',
            N'https://www.vidyapeeth.edu.in',
            '#0B6E4F',
            N'{"attendanceThresholdPercent":75.00,"attendanceEditWindowHours":24,"maxUploadSizeBytes":2097152,"dateFormat":"dd-MMM-yyyy","currencyCode":"INR","twoFactorRequiredRoles":[],"lockoutMaxAttempts":5,"lockoutDurationMinutes":15,"passwordMinLength":8,"passwordHistoryCount":5,"hallTicketRequireClearDues":true,"hallTicketRequireMinAttendance":true}',
            @T3,
            N'seed'
        );

    -- Clone 11 Roles & RolePermissions from Tenant 1
    INSERT INTO CMS.Roles (RoleCode, RoleName, Description, TenantId, createdBy)
    SELECT r.RoleCode, r.RoleName, r.Description, @T3, N'seed'
    FROM CMS.Roles r
    WHERE r.TenantId = 1 AND r.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.Roles r2 WHERE r2.TenantId = @T3 AND r2.RoleCode = r.RoleCode AND r2.isDeleted = 0);

    INSERT INTO CMS.RolePermissions (RoleId, PermissionId, TenantId, createdBy)
    SELECT rNew.RoleId, rp.PermissionId, @T3, N'seed'
    FROM CMS.Roles rOld
    JOIN CMS.RolePermissions rp ON rp.RoleId = rOld.RoleId AND rp.TenantId = 1 AND rp.isDeleted = 0
    JOIN CMS.Roles rNew ON rNew.RoleCode = rOld.RoleCode AND rNew.TenantId = @T3 AND rNew.isDeleted = 0
    WHERE rOld.TenantId = 1 AND rOld.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.RolePermissions x WHERE x.TenantId = @T3 AND x.RoleId = rNew.RoleId AND x.PermissionId = rp.PermissionId AND x.isDeleted = 0);

    -- Academic Year, Semesters, GradeScheme
    IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE TenantId = @T3 AND Name = N'2026-27' AND isDeleted = 0)
        INSERT INTO CMS.AcademicYears (Name, StartDate, EndDate, IsActive, TenantId, createdBy) VALUES (N'2026-27', '2026-07-01', '2027-06-30', 1, @T3, N'seed');
    DECLARE @T3_Yr INT = (SELECT AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @T3 AND IsActive = 1 AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Semesters WHERE TenantId = @T3 AND AcademicYearId = @T3_Yr AND SemesterNo = 1 AND isDeleted = 0)
        INSERT INTO CMS.Semesters (AcademicYearId, SemesterNo, Name, StartDate, EndDate, TenantId, createdBy)
        VALUES (@T3_Yr, 1, N'Semester I', '2026-07-15', '2026-12-20', @T3, N'seed'),
               (@T3_Yr, 2, N'Semester II', '2027-01-10', '2027-06-15', @T3, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE TenantId = @T3 AND Code = N'BCU-NEP' AND isDeleted = 0)
        INSERT INTO CMS.GradeSchemes (Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent, MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, TenantId, createdBy)
        VALUES (N'BCU-NEP', N'Bengaluru City Univ NEP Grading', N'NEP-2024', 40.00, 40.00, 40.00, 1, @T3_Yr, @T3, N'seed');
    DECLARE @T3_Gs INT = (SELECT TOP 1 GradeSchemeId FROM CMS.GradeSchemes WHERE TenantId = @T3 AND Code = N'BCU-NEP' AND isDeleted = 0);

    IF @T3_Gs IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.GradeSchemeDetails WHERE TenantId = @T3 AND GradeSchemeId = @T3_Gs AND isDeleted = 0)
        INSERT INTO CMS.GradeSchemeDetails (GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, Description, TenantId, createdBy)
        VALUES (@T3_Gs, N'O', 90.00, 100.00, 10.00, 1, N'Outstanding', @T3, N'seed'),
               (@T3_Gs, N'A', 70.00, 89.99, 8.50, 1, N'Very Good', @T3, N'seed'),
               (@T3_Gs, N'B', 50.00, 69.99, 6.50, 1, N'Good', @T3, N'seed'),
               (@T3_Gs, N'P', 40.00, 49.99, 4.00, 1, N'Pass', @T3, N'seed'),
               (@T3_Gs, N'F', 0.00, 39.99, 0.00, 0, N'Fail', @T3, N'seed');

    -- Departments & Programs
    IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE TenantId = @T3 AND Code = N'CA' AND isDeleted = 0)
        INSERT INTO CMS.Departments (Code, Name, TenantId, createdBy) VALUES (N'CA', N'Computer Applications', @T3, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Departments WHERE TenantId = @T3 AND Code = N'COM' AND isDeleted = 0)
        INSERT INTO CMS.Departments (Code, Name, TenantId, createdBy) VALUES (N'COM', N'Commerce & Accounting', @T3, N'seed');

    DECLARE @T3_DeptCa INT = (SELECT DepartmentId FROM CMS.Departments WHERE TenantId = @T3 AND Code = N'CA' AND isDeleted = 0);
    DECLARE @T3_DeptCom INT = (SELECT DepartmentId FROM CMS.Departments WHERE TenantId = @T3 AND Code = N'COM' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE TenantId = @T3 AND Code = N'BCA' AND isDeleted = 0)
        INSERT INTO CMS.Programs (DepartmentId, Code, Name, Level, DurationSemesters, GradeSchemeId, TenantId, createdBy)
        VALUES (@T3_DeptCa, N'BCA', N'Bachelor of Computer Applications', 'UG', 6, @T3_Gs, @T3, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Programs WHERE TenantId = @T3 AND Code = N'BCOM' AND isDeleted = 0)
        INSERT INTO CMS.Programs (DepartmentId, Code, Name, Level, DurationSemesters, GradeSchemeId, TenantId, createdBy)
        VALUES (@T3_DeptCom, N'BCOM', N'Bachelor of Commerce (Hons)', 'UG', 6, @T3_Gs, @T3, N'seed');

    DECLARE @T3_PrgBca INT = (SELECT ProgramId FROM CMS.Programs WHERE TenantId = @T3 AND Code = N'BCA' AND isDeleted = 0);
    DECLARE @T3_PrgBcom INT = (SELECT ProgramId FROM CMS.Programs WHERE TenantId = @T3 AND Code = N'BCOM' AND isDeleted = 0);

    -- Courses
    INSERT INTO CMS.Courses (ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, PassMarksPercent, IsElective, TenantId, createdBy)
    SELECT c.ProgramId, 1, c.Code, c.Name, c.Credits, c.CourseType, c.IntM, c.ExtM, 40.00, 0, @T3, N'seed'
    FROM (VALUES
        (@T3_PrgBca, N'BCA101', N'Fundamentals of C Programming', 4.0, 'Theory', 30.00, 70.00),
        (@T3_PrgBca, N'BCA102', N'Computer Architecture', 4.0, 'Theory', 30.00, 70.00),
        (@T3_PrgBca, N'BCA103L', N'C & Web Basics Lab', 2.0, 'Lab', 50.00, 50.00),
        (@T3_PrgBcom, N'BCM101', N'Financial Accounting I', 4.0, 'Theory', 30.00, 70.00),
        (@T3_PrgBcom, N'BCM102', N'Business Economics', 4.0, 'Theory', 30.00, 70.00)
    ) c(ProgramId, Code, Name, Credits, CourseType, IntM, ExtM)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Courses cr WHERE cr.TenantId = @T3 AND cr.Code = c.Code AND cr.isDeleted = 0);

    DECLARE @T3_Bca101 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T3 AND Code = N'BCA101' AND isDeleted = 0);
    DECLARE @T3_Bca102 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T3 AND Code = N'BCA102' AND isDeleted = 0);
    DECLARE @T3_Bcm101 INT = (SELECT CourseId FROM CMS.Courses WHERE TenantId = @T3 AND Code = N'BCM101' AND isDeleted = 0);

    -- Sections & Batches
    IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND AcademicYearId = @T3_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
        INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, TenantId, createdBy) VALUES (@T3_PrgBca, @T3_Yr, 1, N'A', 60, @T3, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE TenantId = @T3 AND ProgramId = @T3_PrgBcom AND AcademicYearId = @T3_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
        INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, TenantId, createdBy) VALUES (@T3_PrgBcom, @T3_Yr, 1, N'A', 60, @T3, N'seed');

    DECLARE @T3_SecBca INT = (SELECT SectionId FROM CMS.Sections WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND AcademicYearId = @T3_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0);
    DECLARE @T3_SecBcom INT = (SELECT SectionId FROM CMS.Sections WHERE TenantId = @T3 AND ProgramId = @T3_PrgBcom AND AcademicYearId = @T3_Yr AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND AdmissionYear = 2026 AND isDeleted = 0)
        INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, TenantId, createdBy) VALUES (@T3_PrgBca, 2026, N'2026-29 BCA', @T3, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE TenantId = @T3 AND ProgramId = @T3_PrgBcom AND AdmissionYear = 2026 AND isDeleted = 0)
        INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, TenantId, createdBy) VALUES (@T3_PrgBcom, 2026, N'2026-29 BCom', @T3, N'seed');

    DECLARE @T3_BatBca INT = (SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND isDeleted = 0);
    DECLARE @T3_BatBcom INT = (SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @T3 AND ProgramId = @T3_PrgBcom AND isDeleted = 0);

    -- Employees
    INSERT INTO CMS.Employees (EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender, DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status, TenantId, createdBy)
    SELECT e.Code, e.Fn, e.Ln, e.Email, e.Mob, e.Dob, e.Gen, e.DeptId, e.Desig, e.JoinDt, e.Exp, e.EType, 'Active', @T3, N'seed'
    FROM (VALUES
        (N'VDP-EMP-001', N'Dr. Kavitha', N'Rao', N'hod.cse@vidyapeeth.edu.in', N'9845511101', '1978-09-10', 'Female', @T3_DeptCa, N'Professor & HOD BCA', '2016-07-01', 14.0, 'Teaching'),
        (N'VDP-EMP-002', N'Arjun', N'Menon', N'fac.arjun@vidyapeeth.edu.in', N'9845511102', '1990-01-18', 'Male', @T3_DeptCa, N'Lecturer Computer Science', '2021-08-01', 5.5, 'Teaching'),
        (N'VDP-EMP-003', N'Sumathi', N'Bhat', N'hod.com@vidyapeeth.edu.in', N'9845511103', '1982-06-22', 'Female', @T3_DeptCom, N'Associate Professor Commerce', '2018-06-01', 11.0, 'Teaching'),
        (N'VDP-EMP-004', N'Neha', N'Iyer', N'acc.neha@vidyapeeth.edu.in', N'9845511104', '1991-04-11', 'Female', @T3_DeptCom, N'Accounts Officer', '2020-05-01', 6.0, 'NonTeaching')
    ) e(Code, Fn, Ln, Email, Mob, Dob, Gen, DeptId, Desig, JoinDt, Exp, EType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Employees em WHERE em.TenantId = @T3 AND em.EmployeeCode = e.Code AND em.isDeleted = 0);

    DECLARE @T3_EmpHod INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T3 AND EmployeeCode = N'VDP-EMP-001' AND isDeleted = 0);
    DECLARE @T3_EmpFac INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T3 AND EmployeeCode = N'VDP-EMP-002' AND isDeleted = 0);
    DECLARE @T3_EmpCom INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T3 AND EmployeeCode = N'VDP-EMP-003' AND isDeleted = 0);
    DECLARE @T3_EmpAcc INT = (SELECT EmployeeId FROM CMS.Employees WHERE TenantId = @T3 AND EmployeeCode = N'VDP-EMP-004' AND isDeleted = 0);

    UPDATE CMS.Departments SET HodEmployeeId = @T3_EmpHod WHERE TenantId = @T3 AND DepartmentId = @T3_DeptCa AND HodEmployeeId IS NULL;
    UPDATE CMS.Departments SET HodEmployeeId = @T3_EmpCom WHERE TenantId = @T3 AND DepartmentId = @T3_DeptCom AND HodEmployeeId IS NULL;

    IF NOT EXISTS (SELECT 1 FROM CMS.LeaveTypes WHERE TenantId = @T3 AND Code = N'CL' AND isDeleted = 0)
        INSERT INTO CMS.LeaveTypes (Code, Name, AnnualQuota, TenantId, createdBy) VALUES (N'CL', N'Casual Leave', 12.0, @T3, N'seed');
    DECLARE @T3_LtCl INT = (SELECT LeaveTypeId FROM CMS.LeaveTypes WHERE TenantId = @T3 AND Code = N'CL' AND isDeleted = 0);
    IF NOT EXISTS (SELECT 1 FROM CMS.LeaveBalances WHERE TenantId = @T3 AND EmployeeId = @T3_EmpFac AND LeaveTypeId = @T3_LtCl AND isDeleted = 0)
        INSERT INTO CMS.LeaveBalances (EmployeeId, LeaveTypeId, AcademicYearId, Balance, TenantId, createdBy) VALUES (@T3_EmpFac, @T3_LtCl, @T3_Yr, 11.0, @T3, N'seed');

    -- All 11 DevQuickRoles Users (Password = Cms@12345, TwoFactorEnabled = 0)
    INSERT INTO CMS.Users (UserName, Email, PasswordHash, MustChangePassword, FailedAttempts, IsActive, TwoFactorEnabled, SecurityStamp, LinkedEntityType, LinkedEntityId, TenantId, createdBy)
    SELECT u.Un, u.Email, @T3_PassHash, 0, 0, 1, 0, NEWID(), u.LType, u.LId, @T3, N'seed'
    FROM (VALUES
        (N'admin',       N'admin@vidyapeeth.edu.in',       CAST(NULL AS VARCHAR(20)), CAST(NULL AS INT)),
        (N'principal',   N'principal@vidyapeeth.edu.in',   NULL, NULL),
        (N'registrar',   N'registrar@vidyapeeth.edu.in',   NULL, NULL),
        (N'hod.cse',     N'hod.cse@vidyapeeth.edu.in',     'Employee', @T3_EmpHod),
        (N'fac.arjun',   N'fac.arjun@vidyapeeth.edu.in',   'Employee', @T3_EmpFac),
        (N'exam.ctrl',   N'exam.ctrl@vidyapeeth.edu.in',   NULL, NULL),
        (N'acc.neha',    N'acc.neha@vidyapeeth.edu.in',    'Employee', @T3_EmpAcc),
        (N'lib.karan',   N'lib.karan@vidyapeeth.edu.in',   NULL, NULL),
        (N'warden.ravi', N'warden.ravi@vidyapeeth.edu.in', NULL, NULL),
        (N'stu.ananya',  N'stu.ananya@vidyapeeth.edu.in',  NULL, NULL),
        (N'par.rajesh',  N'par.rajesh@vidyapeeth.edu.in',  NULL, NULL)
    ) u(Un, Email, LType, LId)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Users us WHERE us.TenantId = @T3 AND us.UserName = u.Un AND us.isDeleted = 0);

    INSERT INTO CMS.UserRoles (UserId, RoleId, TenantId, createdBy)
    SELECT us.UserId, rl.RoleId, @T3, N'seed'
    FROM (VALUES
        (N'admin', 'SA'), (N'principal', 'MG'), (N'registrar', 'RG'), (N'hod.cse', 'HOD'),
        (N'fac.arjun', 'FAC'), (N'exam.ctrl', 'EXC'), (N'acc.neha', 'ACC'), (N'lib.karan', 'LIB'),
        (N'warden.ravi', 'WRD'), (N'stu.ananya', 'STU'), (N'par.rajesh', 'PAR')
    ) m(Un, RCode)
    JOIN CMS.Users us ON us.TenantId = @T3 AND us.UserName = m.Un AND us.isDeleted = 0
    JOIN CMS.Roles rl ON rl.TenantId = @T3 AND rl.RoleCode = m.RCode AND rl.isDeleted = 0
    WHERE NOT EXISTS (SELECT 1 FROM CMS.UserRoles ur WHERE ur.TenantId = @T3 AND ur.UserId = us.UserId AND ur.RoleId = rl.RoleId AND ur.isDeleted = 0);

    DECLARE @T3_FacUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T3 AND UserName = N'fac.arjun' AND isDeleted = 0);
    DECLARE @T3_ExcUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T3 AND UserName = N'exam.ctrl' AND isDeleted = 0);
    DECLARE @T3_AccUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T3 AND UserName = N'acc.neha' AND isDeleted = 0);
    DECLARE @T3_StuUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T3 AND UserName = N'stu.ananya' AND isDeleted = 0);
    DECLARE @T3_ParUid INT = (SELECT UserId FROM CMS.Users WHERE TenantId = @T3 AND UserName = N'par.rajesh' AND isDeleted = 0);

    -- Periods, Rooms, Timetable
    INSERT INTO CMS.Periods (PeriodNo, StartTime, EndTime, IsBreak, TenantId, createdBy)
    SELECT p.No, p.St, p.Et, p.Br, @T3, N'seed'
    FROM (VALUES (1,'09:00','10:00',0),(2,'10:00','11:00',0),(3,'11:00','12:00',0)) p(No, St, Et, Br)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Periods pr WHERE pr.TenantId = @T3 AND pr.PeriodNo = p.No AND pr.isDeleted = 0);

    INSERT INTO CMS.Rooms (Code, Name, Capacity, RoomType, TenantId, createdBy)
    SELECT r.Code, r.Name, r.Cap, r.RType, @T3, N'seed'
    FROM (VALUES (N'VDP-101', N'Room 101 Ground Block', 60, 'Class'), (N'VDP-102', N'Room 102 Commerce Block', 60, 'Class')) r(Code, Name, Cap, RType)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Rooms rm WHERE rm.TenantId = @T3 AND rm.Code = r.Code AND rm.isDeleted = 0);

    DECLARE @T3_P1 INT = (SELECT PeriodId FROM CMS.Periods WHERE TenantId = @T3 AND PeriodNo = 1 AND isDeleted = 0);
    DECLARE @T3_P2 INT = (SELECT PeriodId FROM CMS.Periods WHERE TenantId = @T3 AND PeriodNo = 2 AND isDeleted = 0);
    DECLARE @T3_Rm1 INT = (SELECT RoomId FROM CMS.Rooms WHERE TenantId = @T3 AND Code = N'VDP-101' AND isDeleted = 0);
    DECLARE @T3_Rm2 INT = (SELECT RoomId FROM CMS.Rooms WHERE TenantId = @T3 AND Code = N'VDP-102' AND isDeleted = 0);

    INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, TenantId, createdBy)
    SELECT sa.EmpId, sa.CId, sa.SecId, @T3_Yr, 4, @T3, N'seed'
    FROM (VALUES (@T3_EmpFac, @T3_Bca101, @T3_SecBca), (@T3_EmpHod, @T3_Bca102, @T3_SecBca), (@T3_EmpCom, @T3_Bcm101, @T3_SecBcom)) sa(EmpId, CId, SecId)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations x WHERE x.TenantId = @T3 AND x.CourseId = sa.CId AND x.SectionId = sa.SecId AND x.AcademicYearId = @T3_Yr AND x.EmployeeId = sa.EmpId AND x.isDeleted = 0);

    INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, DayOfWeek, PeriodId, CourseId, EmployeeId, RoomId, TenantId, createdBy)
    SELECT @T3_Yr, tt.SecId, tt.Dow, tt.PId, tt.CId, tt.EmpId, tt.RmId, @T3, N'seed'
    FROM (VALUES (@T3_SecBca, 1, @T3_P1, @T3_Bca101, @T3_EmpFac, @T3_Rm1), (@T3_SecBca, 1, @T3_P2, @T3_Bca102, @T3_EmpHod, @T3_Rm1), (@T3_SecBcom, 1, @T3_P1, @T3_Bcm101, @T3_EmpCom, @T3_Rm2)) tt(SecId, Dow, PId, CId, EmpId, RmId)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries x WHERE x.TenantId = @T3 AND x.AcademicYearId = @T3_Yr AND x.SectionId = tt.SecId AND x.DayOfWeek = tt.Dow AND x.PeriodId = tt.PId AND x.isDeleted = 0);

    -- Quotas, Applications, Students, Guardians
    IF NOT EXISTS (SELECT 1 FROM CMS.Quotas WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND isDeleted = 0)
        INSERT INTO CMS.Quotas (ProgramId, AcademicYearId, Category, Seats, TenantId, createdBy) VALUES (@T3_PrgBca, @T3_Yr, 'General', 60, @T3, N'seed');

    INSERT INTO CMS.Applications (ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender, Email, Mobile, Category, GuardianName, GuardianMobile, Address, PreviousMarksPercent, EntranceScore, SourceChannel, Status, ConsentGivenOn, SubmittedOn, TenantId, createdBy)
    SELECT a.AppNo, @T3_Yr, a.PrgId, a.Fn, a.Ln, a.Dob, a.Gen, a.Email, a.Mob, 'General', N'Rajesh Shetty', N'9845099001', N'Malleshwaram, Bengaluru', a.Marks, a.Ent, 'WalkIn', a.Status, SYSUTCDATETIME(), SYSUTCDATETIME(), @T3, N'seed'
    FROM (VALUES
        (N'VDPAPP26-001', @T3_PrgBca, N'Ananya',  N'Shetty', '2008-05-12', 'Female', N'ananya.s@vidyapeeth.edu.in',  N'9845500001', 90.20, 91.50, 'Admitted'),
        (N'VDPAPP26-002', @T3_PrgBcom, N'Varun',  N'Gowda',  '2008-08-19', 'Male',   N'varun.g@vidyapeeth.edu.in',   N'9845500002', 84.50, 80.00, 'Submitted'),
        (N'VDPAPP26-003', @T3_PrgBca, N'Karthik', N'Hegde',  '2008-02-28', 'Male',   N'karthik.h@vidyapeeth.edu.in', N'9845500012', 89.40, 88.00, 'Verified'),
        (N'VDPAPP26-004', @T3_PrgBca, N'Meghana', N'Naidu',  '2008-07-04', 'Female', N'meghana.n@vidyapeeth.edu.in', N'9845500013', 92.10, 90.50, 'Shortlisted')
    ) a(AppNo, PrgId, Fn, Ln, Dob, Gen, Email, Mob, Marks, Ent, Status)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Applications ap WHERE ap.TenantId = @T3 AND ap.ApplicationNo = a.AppNo AND ap.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.MeritLists WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND AcademicYearId = @T3_Yr AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.MeritLists (ProgramId, AcademicYearId, CriteriaJson, Status, TenantId, createdBy)
        VALUES (@T3_PrgBca, @T3_Yr, N'{"prevMarksWeight":0.4,"entranceWeight":0.6,"round":1}', 'Published', @T3, N'seed');
        DECLARE @T3_Ml INT = SCOPE_IDENTITY();
        DECLARE @T3_Ap3 INT = (SELECT ApplicationId FROM CMS.Applications WHERE TenantId = @T3 AND ApplicationNo = N'VDPAPP26-003' AND isDeleted = 0);
        DECLARE @T3_Ap4 INT = (SELECT ApplicationId FROM CMS.Applications WHERE TenantId = @T3 AND ApplicationNo = N'VDPAPP26-004' AND isDeleted = 0);
        INSERT INTO CMS.MeritListItems (MeritListId, ApplicationId, [Rank], Score, Category, QuotaType, TenantId, createdBy)
        VALUES (@T3_Ml, @T3_Ap4, 1, 91.14, 'General', 'Merit', @T3, N'seed'),
               (@T3_Ml, @T3_Ap3, 2, 88.56, 'General', 'Merit', @T3, N'seed');
    END

    INSERT INTO CMS.Students (EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address, ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, AdmissionDate, ConsentGivenOn, TenantId, createdBy)
    SELECT s.Enr, s.Roll, s.Fn, s.Ln, s.Dob, s.Gen, s.Email, s.Mob, N'Bengaluru, Karnataka', s.Prg, s.Bat, s.Sec, 1, 'Active', '2026-08-01', SYSUTCDATETIME(), @T3, N'seed'
    FROM (VALUES
        (N'26VDP001', N'BCA-01', N'Ananya', N'Shetty',   '2008-05-12', 'Female', N'ananya.s@vidyapeeth.edu.in',  N'9845500001', @T3_PrgBca, @T3_BatBca, @T3_SecBca),
        (N'26VDP002', N'BCA-02', N'Karthik', N'Hegde',   '2008-02-28', 'Male',   N'karthik.h@vidyapeeth.edu.in', N'9845500012', @T3_PrgBca, @T3_BatBca, @T3_SecBca),
        (N'26VDP003', N'BCA-03', N'Meghana', N'Naidu',   '2008-07-04', 'Female', N'meghana.n@vidyapeeth.edu.in', N'9845500013', @T3_PrgBca, @T3_BatBca, @T3_SecBca),
        (N'26VDP004', N'BCA-04', N'Darshan', N'Kulkarni','2008-09-17', 'Male',   N'darshan.k@vidyapeeth.edu.in', N'9845500014', @T3_PrgBca, @T3_BatBca, @T3_SecBca),
        (N'26VDP005', N'BCM-01', N'Pooja',   N'Raghav',  '2008-11-23', 'Female', N'pooja.r@vidyapeeth.edu.in',   N'9845500015', @T3_PrgBcom, @T3_BatBcom, @T3_SecBcom),
        (N'26VDP006', N'BCM-02', N'Nikhil',  N'Kamath',  '2008-04-03', 'Male',   N'nikhil.k@vidyapeeth.edu.in',  N'9845500016', @T3_PrgBcom, @T3_BatBcom, @T3_SecBcom)
    ) s(Enr, Roll, Fn, Ln, Dob, Gen, Email, Mob, Prg, Bat, Sec)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.Students st WHERE st.TenantId = @T3 AND st.EnrolmentNo = s.Enr AND st.isDeleted = 0);

    DECLARE @T3_S1 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T3 AND EnrolmentNo = N'26VDP001' AND isDeleted = 0);
    DECLARE @T3_S2 INT = (SELECT StudentId FROM CMS.Students WHERE TenantId = @T3 AND EnrolmentNo = N'26VDP002' AND isDeleted = 0);

    UPDATE CMS.Users SET LinkedEntityType = 'Student', LinkedEntityId = @T3_S1 WHERE TenantId = @T3 AND UserId = @T3_StuUid AND LinkedEntityId IS NULL;
    IF NOT EXISTS (SELECT 1 FROM CMS.Guardians WHERE TenantId = @T3 AND Mobile = N'9845099001' AND isDeleted = 0)
        INSERT INTO CMS.Guardians (Name, Relation, Mobile, Email, Occupation, UserId, TenantId, createdBy) VALUES (N'Rajesh Shetty', 'Father', N'9845099001', N'par.rajesh@vidyapeeth.edu.in', N'Chartered Accountant', @T3_ParUid, @T3, N'seed');
    DECLARE @T3_G1 INT = (SELECT TOP 1 GuardianId FROM CMS.Guardians WHERE TenantId = @T3 AND Mobile = N'9845099001' AND isDeleted = 0);
    UPDATE CMS.Users SET LinkedEntityType = 'Guardian', LinkedEntityId = @T3_G1 WHERE TenantId = @T3 AND UserId = @T3_ParUid AND LinkedEntityId IS NULL;
    IF @T3_G1 IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CMS.StudentGuardians WHERE TenantId = @T3 AND StudentId = @T3_S1 AND GuardianId = @T3_G1 AND isDeleted = 0)
        INSERT INTO CMS.StudentGuardians (StudentId, GuardianId, IsPrimary, TenantId, createdBy) VALUES (@T3_S1, @T3_G1, 1, @T3, N'seed');

    INSERT INTO CMS.StudentEnrollments (StudentId, AcademicYearId, SemesterNo, SectionId, Status, TenantId, createdBy)
    SELECT st.StudentId, @T3_Yr, 1, st.SectionId, 'Enrolled', @T3, N'seed'
    FROM CMS.Students st
    WHERE st.TenantId = @T3 AND st.isDeleted = 0 AND st.SectionId IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM CMS.StudentEnrollments se WHERE se.TenantId = @T3 AND se.StudentId = st.StudentId AND se.AcademicYearId = @T3_Yr AND se.SemesterNo = 1 AND se.isDeleted = 0);

    -- Attendance Sessions & Alerts
    DECLARE @T3_Tt1 INT = (SELECT TOP 1 EntryId FROM CMS.TimetableEntries WHERE TenantId = @T3 AND SectionId = @T3_SecBca AND CourseId = @T3_Bca101 AND isDeleted = 0);
    INSERT INTO CMS.AttendanceSessions (AcademicYearId, SectionId, CourseId, EmployeeId, PeriodId, SessionDate, TimetableEntryId, IsLocked, TenantId, createdBy)
    SELECT @T3_Yr, @T3_SecBca, @T3_Bca101, @T3_EmpFac, @T3_P1, d.Dt, @T3_Tt1, 0, @T3, N'seed'
    FROM (VALUES ('2026-11-04'),('2026-11-05')) d(Dt)
    WHERE NOT EXISTS (SELECT 1 FROM CMS.AttendanceSessions x WHERE x.TenantId = @T3 AND x.SectionId = @T3_SecBca AND x.CourseId = @T3_Bca101 AND x.PeriodId = @T3_P1 AND x.SessionDate = d.Dt AND x.isDeleted = 0);

    INSERT INTO CMS.AttendanceDetails (SessionId, StudentId, Status, TenantId, createdBy)
    SELECT sess.SessionId, st.StudentId, CASE WHEN st.StudentId = @T3_S2 AND sess.SessionDate = '2026-11-05' THEN 'A' ELSE 'P' END, @T3, N'seed'
    FROM CMS.AttendanceSessions sess
    JOIN CMS.Students st ON st.TenantId = @T3 AND st.SectionId = @T3_SecBca AND st.isDeleted = 0
    WHERE sess.TenantId = @T3 AND sess.SectionId = @T3_SecBca AND sess.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails ad WHERE ad.TenantId = @T3 AND ad.SessionId = sess.SessionId AND ad.StudentId = st.StudentId AND ad.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceAlerts WHERE TenantId = @T3 AND StudentId = @T3_S2 AND isDeleted = 0)
        INSERT INTO CMS.AttendanceAlerts (StudentId, CourseId, RecordedPercent, ThresholdPercent, TenantId, createdBy) VALUES (@T3_S2, @T3_Bca101, 50.00, 75.00, @T3, N'seed');

    -- Exams, Schedules, Marks, Results, Fees, Notices, Grievances
    IF NOT EXISTS (SELECT 1 FROM CMS.ExamTypes WHERE TenantId = @T3 AND Name = N'Internal Test' AND isDeleted = 0)
        INSERT INTO CMS.ExamTypes (Name, Category, WeightagePercent, TenantId, createdBy) VALUES (N'Internal Test', 'Internal', 30.00, @T3, N'seed');
    IF NOT EXISTS (SELECT 1 FROM CMS.ExamTypes WHERE TenantId = @T3 AND Name = N'University Exam' AND isDeleted = 0)
        INSERT INTO CMS.ExamTypes (Name, Category, WeightagePercent, TenantId, createdBy) VALUES (N'University Exam', 'SemesterEnd', 70.00, @T3, N'seed');

    DECLARE @T3_EtInt INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T3 AND Category = 'Internal' AND isDeleted = 0);
    DECLARE @T3_EtEse INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @T3 AND Category = 'SemesterEnd' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Exams WHERE TenantId = @T3 AND Name = N'BCA Sem I Internal Oct 2026' AND isDeleted = 0)
        INSERT INTO CMS.Exams (AcademicYearId, SemesterNo, ProgramId, Name, Status, TenantId, createdBy) VALUES (@T3_Yr, 1, @T3_PrgBca, N'BCA Sem I Internal Oct 2026', 'Published', @T3, N'seed');
    DECLARE @T3_Exm1 INT = (SELECT TOP 1 ExamId FROM CMS.Exams WHERE TenantId = @T3 AND Name = N'BCA Sem I Internal Oct 2026' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE TenantId = @T3 AND ExamId = @T3_Exm1 AND CourseId = @T3_Bca101 AND isDeleted = 0)
        INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, TenantId, createdBy)
        VALUES (@T3_Exm1, @T3_Bca101, @T3_EtInt, '2026-10-15', '10:00', '11:30', 30.00, @T3_Rm1, @T3_EmpFac, @T3, N'seed');
    DECLARE @T3_Sch1 INT = (SELECT TOP 1 ScheduleId FROM CMS.ExamSchedules WHERE TenantId = @T3 AND ExamId = @T3_Exm1 AND CourseId = @T3_Bca101 AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Marks WHERE TenantId = @T3 AND ExamId = @T3_Exm1 AND CourseId = @T3_Bca101 AND StudentId = @T3_S1 AND isDeleted = 0)
        INSERT INTO CMS.Marks (ExamId, CourseId, ExamTypeId, ExamScheduleId, StudentId, MarksObtained, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn, TenantId, createdBy)
        VALUES (@T3_Exm1, @T3_Bca101, @T3_EtInt, @T3_Sch1, @T3_S1, 26.00, 1, @T3_FacUid, SYSUTCDATETIME(), @T3_ExcUid, SYSUTCDATETIME(), @T3, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.Results WHERE TenantId = @T3 AND ExamId = @T3_Exm1 AND StudentId = @T3_S1 AND isDeleted = 0)
        INSERT INTO CMS.Results (ExamId, StudentId, TotalMarks, Percentage, Sgpa, Cgpa, ResultStatus, BacklogCount, PublishedOn, TenantId, createdBy)
        VALUES (@T3_Exm1, @T3_S1, 86.00, 86.00, 8.80, 8.80, 'Pass', 0, SYSUTCDATETIME(), @T3, N'seed');

    IF NOT EXISTS (SELECT 1 FROM CMS.FeeHeads WHERE TenantId = @T3 AND Code = N'TUITION' AND isDeleted = 0)
        INSERT INTO CMS.FeeHeads (Code, Name, HeadType, TenantId, createdBy) VALUES (N'TUITION', N'Semester Tuition Fee', 'Tuition', @T3, N'seed');
    DECLARE @T3_FhTui INT = (SELECT FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @T3 AND Code = N'TUITION' AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructures WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND isDeleted = 0)
        INSERT INTO CMS.FeeStructures (ProgramId, AcademicYearId, YearNo, Category, Name, TenantId, createdBy) VALUES (@T3_PrgBca, @T3_Yr, 1, N'General', N'BCA Annual Tuition Fee', @T3, N'seed');
    DECLARE @T3_Fs1 INT = (SELECT TOP 1 FeeStructureId FROM CMS.FeeStructures WHERE TenantId = @T3 AND ProgramId = @T3_PrgBca AND isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructureDetails WHERE TenantId = @T3 AND FeeStructureId = @T3_Fs1 AND isDeleted = 0)
        INSERT INTO CMS.FeeStructureDetails (FeeStructureId, FeeHeadId, Term, Amount, DueDate, TenantId, createdBy) VALUES (@T3_Fs1, @T3_FhTui, 1, 45000.00, '2026-12-31', @T3, N'seed');
    DECLARE @T3_Fsd1 INT = (SELECT TOP 1 FeeStructureDetailId FROM CMS.FeeStructureDetails WHERE TenantId = @T3 AND FeeStructureId = @T3_Fs1 AND isDeleted = 0);

    INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, TenantId, createdBy)
    SELECT st.StudentId, @T3_Fsd1, @T3_FhTui, @T3_Yr, 1, 'FeeStructure', 45000.00, 0.00, 0.00, CASE WHEN st.StudentId = @T3_S1 THEN 45000.00 ELSE 0.00 END, '2026-12-31', CASE WHEN st.StudentId = @T3_S1 THEN 'Paid' ELSE 'Pending' END, @T3, N'seed'
    FROM CMS.Students st
    WHERE st.TenantId = @T3 AND st.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands d WHERE d.TenantId = @T3 AND d.StudentId = st.StudentId AND d.FeeHeadId = @T3_FhTui AND d.AcademicYearId = @T3_Yr AND d.Term = 1 AND d.isDeleted = 0);

    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T3 AND ReceiptNo = N'RCP26V-0001' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26V-0001', @T3_S1, 'Cash', 45000.00, '2026-08-05', 'Success', @T3_AccUid, @T3, N'seed');
        DECLARE @T3_Pay1 BIGINT = SCOPE_IDENTITY();
        DECLARE @T3_DemPaid BIGINT = (SELECT TOP 1 DemandId FROM CMS.StudentFeeDemands WHERE TenantId = @T3 AND StudentId = @T3_S1 AND FeeHeadId = @T3_FhTui AND isDeleted = 0);
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy) VALUES (@T3_Pay1, @T3_DemPaid, 45000.00, @T3, N'seed');
    END

    IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE TenantId = @T3 AND ReceiptNo = N'RCP26V-0002' AND isDeleted = 0)
    BEGIN
        UPDATE TOP (1) CMS.StudentFeeDemands SET PaidAmount = 45000.00, Status = 'Paid' WHERE TenantId = @T3 AND StudentId = @T3_S2 AND FeeHeadId = @T3_FhTui AND Status = 'Pending' AND isDeleted = 0;
        INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, Status, CollectedBy, TenantId, createdBy)
        VALUES (N'RCP26V-0002', @T3_S2, 'Online', 45000.00, '2026-09-12', 'Success', @T3_AccUid, @T3, N'seed');
        INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, TenantId, createdBy)
        SELECT SCOPE_IDENTITY(), DemandId, 45000.00, @T3, N'seed' FROM CMS.StudentFeeDemands WHERE TenantId = @T3 AND StudentId = @T3_S2 AND FeeHeadId = @T3_FhTui AND isDeleted = 0;
    END

    IF NOT EXISTS (SELECT 1 FROM CMS.Notices WHERE TenantId = @T3 AND Title = N'Vidyapeeth Orientation Week Notice' AND isDeleted = 0)
    BEGIN
        INSERT INTO CMS.Notices (Title, Body, PublishOn, Status, TenantId, createdBy)
        VALUES (N'Vidyapeeth Orientation Week Notice', N'Welcome newly admitted BCA and B.Com batches to Malleshwaram campus.', SYSUTCDATETIME(), 'Published', @T3, N'seed');
        DECLARE @T3_Ntc1 INT = SCOPE_IDENTITY();
        INSERT INTO CMS.NoticeTargets (NoticeId, TargetType, TenantId, createdBy) VALUES (@T3_Ntc1, 'All', @T3, N'seed');
    END

    IF NOT EXISTS (SELECT 1 FROM CMS.Grievances WHERE TenantId = @T3 AND TicketNo = N'GRV-VDP-001' AND isDeleted = 0)
        INSERT INTO CMS.Grievances (TicketNo, RaisedByUserId, StudentId, Category, Subject, Description, Priority, Status, TenantId, createdBy)
        VALUES (N'GRV-VDP-001', @T3_StuUid, @T3_S1, 'Academic', N'Request for evening Python workshop', N'BCA Sem I students request an extra practical lab session.', 'Low', 'Open', @T3, N'seed');

    -- Optional underlying Library/Hostel/Transport rows in vidyapeeth DB (blocked on STARTER until upgraded)
    IF NOT EXISTS (SELECT 1 FROM CMS.Books WHERE TenantId = @T3 AND Isbn = N'9780131103627' AND isDeleted = 0)
        INSERT INTO CMS.Books (Isbn, Title, Author, Publisher, Category, Type, TenantId, createdBy) VALUES (N'9780131103627', N'The C Programming Language', N'Kernighan & Ritchie', N'Prentice Hall', N'Programming', 'Book', @T3, N'seed');

    COMMIT TRAN;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    THROW;
END CATCH;
GO

/* ============================================================================
   SUMMARY CHECK ACROSS ALL 3 COLLEGES
   ============================================================================ */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;

SELECT
    t.TenantId,
    t.Slug,
    t.CollegeCode,
    p.Code AS PlanCode,
    (SELECT COUNT(*) FROM CMS.Users u WHERE u.TenantId = t.TenantId AND u.isDeleted = 0) AS Users,
    (SELECT COUNT(*) FROM CMS.Employees e WHERE e.TenantId = t.TenantId AND e.isDeleted = 0) AS Employees,
    (SELECT COUNT(*) FROM CMS.Courses c WHERE c.TenantId = t.TenantId AND c.isDeleted = 0) AS Courses,
    (SELECT COUNT(*) FROM CMS.Students s WHERE s.TenantId = t.TenantId AND s.isDeleted = 0) AS Students,
    (SELECT COUNT(*) FROM CMS.TimetableEntries tt WHERE tt.TenantId = t.TenantId AND tt.isDeleted = 0) AS TimetableSlots,
    (SELECT COUNT(*) FROM CMS.Results r WHERE r.TenantId = t.TenantId AND r.isDeleted = 0) AS Results,
    (SELECT COUNT(*) FROM CMS.StudentFeeDemands d WHERE d.TenantId = t.TenantId AND d.Status = 'Pending' AND d.isDeleted = 0) AS PendingFees,
    (SELECT COUNT(*) FROM CMS.Books b WHERE b.TenantId = t.TenantId AND b.isDeleted = 0) AS Books,
    (SELECT COUNT(*) FROM CMS.Hostels h WHERE h.TenantId = t.TenantId AND h.isDeleted = 0) AS Hostels,
    (SELECT COUNT(*) FROM CMS.Routes rt WHERE rt.TenantId = t.TenantId AND rt.isDeleted = 0) AS Routes,
    (SELECT COUNT(*) FROM CMS.BiometricSyncLogs bio WHERE bio.TenantId = t.TenantId AND bio.isDeleted = 0) AS BioLogs
FROM CMS.Tenants t
JOIN CMS.Plans p ON p.PlanId = t.PlanId
WHERE t.Slug IN (N'academixone', N'mitpune', N'vidyapeeth') AND t.isDeleted = 0
ORDER BY t.TenantId;
GO
