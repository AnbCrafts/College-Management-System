/* ============================================================================
   Project     : College Management System (CMS)
   File        : DB/CMS_sample_data.sql
   Purpose     : Idempotent baseline seed data and realistic sample records
                 across all CMS schema domains for development & testing.
   Created On  : 2026-12-02 13:25:00 IST
   Created By  : anb and avi
   Last Updated: 2026-12-03 19:30:00 IST (anb) - Added Multi-Tenant Plans, PlatformUsers & Tenant 1 seed (Phase MT-1.7)
   ============================================================================ */

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

USE [CMS];
GO

EXEC sys.sp_set_session_context @key = N'TenantId', @value = 1;
EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 1;
GO

BEGIN TRANSACTION;

/* ============================================================================
   0. PLATFORM & MULTI-TENANCY SEED (PLANS, PLATFORM ADMIN, TENANT 1)
   ============================================================================ */

;WITH PlanSeed (Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr, MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic) AS (
    SELECT N'STARTER',    N'Starter Campus',    N'Core Admissions, SIS, Attendance, Timetable & Fees',            9999.00,  99999.00,  1500,  150, 10240,  N'["AUTH","MST","ADM","STU","FAC","TT","ATT","EXM","FEE","COM","POR","RPT"]', 1 UNION ALL
    SELECT N'GROWTH',     N'Growth Campus',     N'Adds Library OPAC, Hostel, Transport & Regulatory Exports',    19999.00, 199999.00,  5000,  500, 51200,  N'["AUTH","MST","ADM","STU","FAC","TT","ATT","EXM","FEE","LIB","HST","TRN","COM","POR","RPT"]', 1 UNION ALL
    SELECT N'ENTERPRISE', N'University Suite',  N'High-capacity multi-campus suite with Biometric & Priority SLA',39999.00, 399999.00, 20000, 2000, 204800, N'["AUTH","MST","ADM","STU","FAC","TT","ATT","EXM","FEE","LIB","HST","TRN","COM","POR","RPT","BIO"]', 1
)
INSERT INTO CMS.Plans (Code, Name, [Description], MonthlyPriceInr, AnnualPriceInr, MaxStudents, MaxStaff, MaxStorageMb, EnabledModulesJson, IsPublic, createdBy, logs)
SELECT ps.Code, ps.Name, ps.[Description], ps.MonthlyPriceInr, ps.AnnualPriceInr, ps.MaxStudents, ps.MaxStaff, ps.MaxStorageMb, ps.EnabledModulesJson, ps.IsPublic, N'anb', N'Initial SaaS plan seed'
FROM PlanSeed ps
WHERE NOT EXISTS (SELECT 1 FROM CMS.Plans p WHERE p.Code = ps.Code AND p.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.PlatformUsers WHERE UserName = N'platform.admin' AND isDeleted = 0)
    INSERT INTO CMS.PlatformUsers (UserName, Email, PasswordHash, RoleCode, IsActive, TwoFactorEnabled, createdBy, logs)
    VALUES (N'platform.admin', N'platform.admin@cms-saas.in', N'DEV_SEED_HASH_PLACEHOLDER', 'PSA', 1, 0, N'anb', N'Initial Platform SuperAdmin seed (rotate password before login)');

DECLARE @EnterprisePlanId INT = (SELECT TOP (1) PlanId FROM CMS.Plans WHERE Code = N'ENTERPRISE' AND isDeleted = 0 ORDER BY PlanId);

IF NOT EXISTS (SELECT 1 FROM CMS.Tenants WHERE TenantId = 1)
BEGIN
    SET IDENTITY_INSERT CMS.Tenants ON;
    INSERT INTO CMS.Tenants (TenantId, Slug, CollegeCode, Name, PlanId, [Status], SubscriptionStartsOn, SubscriptionEndsOn, createdBy, logs)
    VALUES (1, N'academixone', N'ACADEMIXONE', N'AcademixOne Institute of Technology', @EnterprisePlanId, 'Active', '2026-07-01', '2027-06-30', N'anb', N'Initial Tenant 1 seed');
    SET IDENTITY_INSERT CMS.Tenants OFF;
END
ELSE IF EXISTS (SELECT 1 FROM CMS.Tenants t JOIN CMS.Plans p ON p.PlanId = t.PlanId WHERE t.TenantId = 1 AND p.Code = N'STARTER')
BEGIN
    UPDATE CMS.Tenants SET PlanId = @EnterprisePlanId WHERE TenantId = 1;
END

IF NOT EXISTS (SELECT 1 FROM CMS.TenantSubscriptions WHERE TenantId = 1 AND [Status] = 'Active' AND isDeleted = 0)
    INSERT INTO CMS.TenantSubscriptions (TenantId, PlanId, BillingCycle, AmountInr, StartsOn, EndsOn, [Status], createdBy, logs)
    VALUES (1, @EnterprisePlanId, 'Annual', 399999.00, '2026-07-01', '2027-06-30', 'Active', N'anb', N'Initial Tenant 1 active subscription');

;WITH SeqSeed (SequenceName, Prefix) AS (
    SELECT 'ApplicationNo', N'APP-2026-' UNION ALL
    SELECT 'EnrolmentNo',   N'26ENR'     UNION ALL
    SELECT 'HallTicketNo',  N'HT-2026-'  UNION ALL
    SELECT 'ReceiptNo',     N'RCP-2627-'
)
INSERT INTO CMS.TenantSequences (TenantId, SequenceName, CurrentValue, Prefix, createdBy, logs)
SELECT 1, s.SequenceName, 0, s.Prefix, N'anb', N'Initial Tenant 1 sequence seed'
FROM SeqSeed s
WHERE NOT EXISTS (SELECT 1 FROM CMS.TenantSequences ts WHERE ts.TenantId = 1 AND ts.SequenceName = s.SequenceName);

/* ============================================================================
   1. SECURITY SEED: ROLES, PERMISSIONS, ROLE-PERMISSIONS, USERS & USER-ROLES
   ============================================================================ */

;WITH RoleSeed (RoleCode, RoleName, [Description]) AS (
    SELECT 'SA',  N'Super Admin',               N'Full system administration and configuration' UNION ALL
    SELECT 'MG',  N'Management / Principal',    N'Executive oversight, approvals, and MIS dashboards' UNION ALL
    SELECT 'RG',  N'Registrar / Admin Staff',   N'Admissions, SIS records, certificates, and student masters' UNION ALL
    SELECT 'HOD', N'Head of Department',        N'Department faculty, timetable, attendance, and leave approvals' UNION ALL
    SELECT 'FAC', N'Faculty',                   N'Teaching, attendance marking, and internal marks entry' UNION ALL
    SELECT 'EXC', N'Exam Controller',           N'Exam scheduling, hall tickets, marks lock, and results publication' UNION ALL
    SELECT 'ACC', N'Accountant',                N'Fee structures, demands, counter receipts, concessions, and Tally exports' UNION ALL
    SELECT 'LIB', N'Librarian',                 N'Book catalog, circulation, reservations, and overdue fines' UNION ALL
    SELECT 'WRD', N'Hostel / Transport Warden', N'Hostel room allocation and transport route/pass management' UNION ALL
    SELECT 'STU', N'Student',                   N'Student self-service portal' UNION ALL
    SELECT 'PAR', N'Parent / Guardian',         N'Parent self-service portal for linked wards'
)
INSERT INTO CMS.Roles (RoleCode, RoleName, [Description], createdBy, logs)
SELECT rs.RoleCode, rs.RoleName, rs.[Description], N'anb', N'Initial baseline role seed'
FROM RoleSeed rs
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.Roles r WHERE r.RoleCode = rs.RoleCode AND r.isDeleted = 0
);

;WITH PermSeed (Code, Module, [Description]) AS (
    SELECT N'users.manage',          N'Security',       N'Create, update, lock/unlock, and deactivate user accounts' UNION ALL
    SELECT N'roles.manage',          N'Security',       N'Manage RBAC roles and permission assignments' UNION ALL
    SELECT N'master.manage',         N'MasterData',     N'Manage academic years, departments, programs, courses, grade schemes' UNION ALL
    SELECT N'admissions.review',     N'Admissions',     N'Review and verify applicant profiles and documents' UNION ALL
    SELECT N'admissions.merit',      N'Admissions',     N'Generate and publish merit lists and confirm admissions' UNION ALL
    SELECT N'students.view',         N'SIS',            N'View student 360 profiles' UNION ALL
    SELECT N'students.promote',      N'SIS',            N'Execute semester promotions and section enrollments' UNION ALL
    SELECT N'students.certificates', N'SIS',            N'Issue bonafide and transfer certificates' UNION ALL
    SELECT N'faculty.manage',        N'Faculty',        N'Manage faculty profiles and subject allocations' UNION ALL
    SELECT N'leaves.approve',        N'Faculty',        N'Approve or reject staff leave applications' UNION ALL
    SELECT N'timetable.manage',      N'Timetable',      N'Create and update clash-free timetables and substitutions' UNION ALL
    SELECT N'attendance.mark',       N'Attendance',     N'Mark and view class attendance sessions' UNION ALL
    SELECT N'attendance.approve-edit', N'Attendance',   N'Approve faculty attendance edit requests' UNION ALL
    SELECT N'attendance.condone',    N'Attendance',     N'Approve student attendance shortage condonations' UNION ALL
    SELECT N'exams.schedule',        N'Examinations',   N'Create exams, schedules, and generate hall tickets' UNION ALL
    SELECT N'marks.enter',           N'Examinations',   N'Enter student assessment marks' UNION ALL
    SELECT N'marks.approve',         N'Examinations',   N'Lock and approve entered marks and revaluations' UNION ALL
    SELECT N'results.process',       N'Examinations',   N'Compute SGPA, CGPA, grades, and backlogs' UNION ALL
    SELECT N'results.publish',       N'Examinations',   N'Publish compiled examination results' UNION ALL
    SELECT N'fees.collect',          N'Fees',           N'Generate fee demands and collect fee payments' UNION ALL
    SELECT N'fees.refund',           N'Fees',           N'Approve concessions and process fee refunds' UNION ALL
    SELECT N'library.issue',         N'Library',        N'Issue, return, renew, and fine library books' UNION ALL
    SELECT N'hostel.manage',         N'Hostel',         N'Manage hostels, rooms, and student allocations' UNION ALL
    SELECT N'transport.manage',      N'Transport',      N'Manage bus routes, stops, vehicles, and passes' UNION ALL
    SELECT N'notices.publish',       N'Communication',  N'Publish circulars, notices, and campus events' UNION ALL
    SELECT N'grievances.manage',     N'Communication',  N'Assign, respond to, and resolve grievance tickets' UNION ALL
    SELECT N'reports.view',          N'Reports',        N'View operational dashboards and MIS reports' UNION ALL
    SELECT N'reports.regulatory',    N'Reports',        N'Export statutory, Tally, payroll, and university reports' UNION ALL
    SELECT N'audit.view',            N'Audit',          N'Search and inspect immutable audit logs'
)
INSERT INTO CMS.Permissions (Code, Module, [Description], createdBy, logs)
SELECT ps.Code, ps.Module, ps.[Description], N'anb', N'Initial baseline permission seed'
FROM PermSeed ps
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.Permissions p WHERE p.Code = ps.Code AND p.isDeleted = 0
);

/* Grant all permissions to Super Admin (SA) */
INSERT INTO CMS.RolePermissions (RoleId, PermissionId, createdBy, logs)
SELECT r.RoleId, p.PermissionId, N'anb', N'SA full permission grant'
FROM CMS.Roles r
CROSS JOIN CMS.Permissions p
WHERE r.RoleCode = 'SA' AND r.isDeleted = 0 AND p.isDeleted = 0
  AND NOT EXISTS (
      SELECT 1 FROM CMS.RolePermissions rp
      WHERE rp.RoleId = r.RoleId AND rp.PermissionId = p.PermissionId
  );

/* Grant domain-specific permissions to remaining roles */
;WITH RolePermMap (RoleCode, PermCode) AS (
    SELECT 'MG', N'reports.view' UNION ALL
    SELECT 'MG', N'reports.regulatory' UNION ALL
    SELECT 'MG', N'audit.view' UNION ALL
    SELECT 'MG', N'students.view' UNION ALL
    SELECT 'MG', N'leaves.approve' UNION ALL
    SELECT 'MG', N'attendance.condone' UNION ALL
    SELECT 'MG', N'fees.refund' UNION ALL
    SELECT 'RG', N'master.manage' UNION ALL
    SELECT 'RG', N'admissions.review' UNION ALL
    SELECT 'RG', N'admissions.merit' UNION ALL
    SELECT 'RG', N'students.view' UNION ALL
    SELECT 'RG', N'students.promote' UNION ALL
    SELECT 'RG', N'students.certificates' UNION ALL
    SELECT 'RG', N'notices.publish' UNION ALL
    SELECT 'HOD', N'students.view' UNION ALL
    SELECT 'HOD', N'faculty.manage' UNION ALL
    SELECT 'HOD', N'leaves.approve' UNION ALL
    SELECT 'HOD', N'timetable.manage' UNION ALL
    SELECT 'HOD', N'attendance.approve-edit' UNION ALL
    SELECT 'HOD', N'attendance.condone' UNION ALL
    SELECT 'HOD', N'reports.view' UNION ALL
    SELECT 'FAC', N'students.view' UNION ALL
    SELECT 'FAC', N'attendance.mark' UNION ALL
    SELECT 'FAC', N'marks.enter' UNION ALL
    SELECT 'EXC', N'exams.schedule' UNION ALL
    SELECT 'EXC', N'marks.approve' UNION ALL
    SELECT 'EXC', N'results.process' UNION ALL
    SELECT 'EXC', N'results.publish' UNION ALL
    SELECT 'ACC', N'fees.collect' UNION ALL
    SELECT 'ACC', N'fees.refund' UNION ALL
    SELECT 'ACC', N'reports.view' UNION ALL
    SELECT 'ACC', N'reports.regulatory' UNION ALL
    SELECT 'LIB', N'library.issue' UNION ALL
    SELECT 'WRD', N'hostel.manage' UNION ALL
    SELECT 'WRD', N'transport.manage'
)
INSERT INTO CMS.RolePermissions (RoleId, PermissionId, createdBy, logs)
SELECT r.RoleId, p.PermissionId, N'anb', N'Baseline role permission mapping'
FROM RolePermMap m
JOIN CMS.Roles r ON r.RoleCode = m.RoleCode AND r.isDeleted = 0
JOIN CMS.Permissions p ON p.Code = m.PermCode AND p.isDeleted = 0
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.RolePermissions rp
    WHERE rp.RoleId = r.RoleId AND rp.PermissionId = p.PermissionId
);

/* Sample users (PasswordHash uses dev placeholder; rotate at deploy/runtime with PBKDF2-SHA256 >= 600k) */
;WITH UserSeed (UserName, Email, MustChangePassword, TwoFactorEnabled, LinkedEntityType) AS (
    SELECT N'admin',      N'admin@cms.edu.in',      1, 1, NULL UNION ALL
    SELECT N'principal',  N'principal@cms.edu.in',  1, 0, NULL UNION ALL
    SELECT N'registrar',  N'registrar@cms.edu.in',  1, 0, NULL UNION ALL
    SELECT N'hod.cse',    N'hod.cse@cms.edu.in',    1, 0, 'Employee' UNION ALL
    SELECT N'fac.arjun',  N'arjun.k@cms.edu.in',    1, 0, 'Employee' UNION ALL
    SELECT N'exam.ctrl',  N'coe@cms.edu.in',        1, 1, NULL UNION ALL
    SELECT N'acc.neha',   N'accounts@cms.edu.in',   1, 1, 'Employee' UNION ALL
    SELECT N'lib.karan',  N'library@cms.edu.in',    1, 0, NULL UNION ALL
    SELECT N'warden.ravi',N'warden@cms.edu.in',     1, 0, NULL UNION ALL
    SELECT N'stu.ananya', N'ananya.s@cms.edu.in',   1, 0, 'Student' UNION ALL
    SELECT N'par.rajesh', N'rajesh.s@example.com',  1, 0, 'Guardian'
)
INSERT INTO CMS.Users (UserName, Email, PasswordHash, MustChangePassword, TwoFactorEnabled, LinkedEntityType, createdBy, logs)
SELECT us.UserName, us.Email,
       N'PBKDF2-SHA256$600000$DEV_SEED_SALT_ROTATE_ME$DEV_SEED_HASH_PLACEHOLDER',
       us.MustChangePassword, us.TwoFactorEnabled, us.LinkedEntityType,
       N'anb', N'Initial sample user seed (rotate password before login)'
FROM UserSeed us
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.Users u WHERE u.UserName = us.UserName AND u.isDeleted = 0
);

;WITH UserRoleSeed (UserName, RoleCode) AS (
    SELECT N'admin',       'SA'  UNION ALL
    SELECT N'principal',   'MG'  UNION ALL
    SELECT N'registrar',   'RG'  UNION ALL
    SELECT N'hod.cse',     'HOD' UNION ALL
    SELECT N'fac.arjun',   'FAC' UNION ALL
    SELECT N'exam.ctrl',   'EXC' UNION ALL
    SELECT N'acc.neha',    'ACC' UNION ALL
    SELECT N'lib.karan',   'LIB' UNION ALL
    SELECT N'warden.ravi', 'WRD' UNION ALL
    SELECT N'stu.ananya',  'STU' UNION ALL
    SELECT N'par.rajesh',  'PAR'
)
INSERT INTO CMS.UserRoles (UserId, RoleId, createdBy, logs)
SELECT u.UserId, r.RoleId, N'anb', N'Initial user-role assignment'
FROM UserRoleSeed urs
JOIN CMS.Users u ON u.UserName = urs.UserName AND u.isDeleted = 0
JOIN CMS.Roles r ON r.RoleCode = urs.RoleCode AND r.isDeleted = 0
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.UserRoles ur WHERE ur.UserId = u.UserId AND ur.RoleId = r.RoleId
);

/* ============================================================================
   2. MASTER DATA SEED
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE Name = N'2025-26' AND isDeleted = 0)
    INSERT INTO CMS.AcademicYears (Name, StartDate, EndDate, IsActive, createdBy, logs)
    VALUES (N'2025-26', '2025-07-01', '2026-06-30', 0, N'anb', N'Prior academic year seed');

IF NOT EXISTS (SELECT 1 FROM CMS.AcademicYears WHERE Name = N'2026-27' AND isDeleted = 0)
    INSERT INTO CMS.AcademicYears (Name, StartDate, EndDate, IsActive, createdBy, logs)
    VALUES (N'2026-27', '2026-07-01', '2027-06-30', 1, N'anb', N'Active academic year 2026-27 seed');

DECLARE @ActiveYearId INT = (SELECT AcademicYearId FROM CMS.AcademicYears WHERE Name = N'2026-27' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Semesters WHERE AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND isDeleted = 0)
    INSERT INTO CMS.Semesters (AcademicYearId, SemesterNo, Name, StartDate, EndDate, createdBy, logs)
    VALUES (@ActiveYearId, 1, N'Odd Semester 2026', '2026-07-15', '2026-12-20', N'anb', N'Seed Odd Semester');

IF NOT EXISTS (SELECT 1 FROM CMS.Semesters WHERE AcademicYearId = @ActiveYearId AND SemesterNo = 2 AND isDeleted = 0)
    INSERT INTO CMS.Semesters (AcademicYearId, SemesterNo, Name, StartDate, EndDate, createdBy, logs)
    VALUES (@ActiveYearId, 2, N'Even Semester 2027', '2027-01-10', '2027-05-30', N'anb', N'Seed Even Semester');

IF NOT EXISTS (SELECT 1 FROM CMS.GradeSchemes WHERE Code = N'CBCS-10PT' AND isDeleted = 0)
    INSERT INTO CMS.GradeSchemes (Code, Name, Regulation, PassMarksPercent, MinSubjectInternalPercent, MinSubjectExternalPercent, IsDefault, EffectiveFromAcademicYearId, createdBy, logs)
    VALUES (N'CBCS-10PT', N'CBCS 10-Point Grading Scale', N'UGC-CBCS-2026', 40.00, 40.00, 35.00, 1, @ActiveYearId, N'anb', N'Default CBCS 10-point regulation');

DECLARE @GradeSchemeId INT = (SELECT GradeSchemeId FROM CMS.GradeSchemes WHERE Code = N'CBCS-10PT' AND isDeleted = 0);

;WITH GradeBandSeed (Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, [Description]) AS (
    SELECT N'O',  90.00, 100.00, 10.00, 1, N'Outstanding' UNION ALL
    SELECT N'A+', 80.00,  89.99,  9.00, 1, N'Excellent' UNION ALL
    SELECT N'A',  70.00,  79.99,  8.00, 1, N'Very Good' UNION ALL
    SELECT N'B+', 60.00,  69.99,  7.00, 1, N'Good' UNION ALL
    SELECT N'B',  50.00,  59.99,  6.00, 1, N'Above Average' UNION ALL
    SELECT N'C',  40.00,  49.99,  5.00, 1, N'Pass' UNION ALL
    SELECT N'F',   0.00,  39.99,  0.00, 0, N'Fail'
)
INSERT INTO CMS.GradeSchemeDetails (GradeSchemeId, Grade, MinPercent, MaxPercent, GradePoint, IsPassGrade, [Description], createdBy, logs)
SELECT @GradeSchemeId, g.Grade, g.MinPercent, g.MaxPercent, g.GradePoint, g.IsPassGrade, g.[Description], N'anb', N'CBCS grade band seed'
FROM GradeBandSeed g
WHERE NOT EXISTS (
    SELECT 1 FROM CMS.GradeSchemeDetails d WHERE d.GradeSchemeId = @GradeSchemeId AND d.Grade = g.Grade AND d.isDeleted = 0
);

;WITH DeptSeed (Code, Name) AS (
    SELECT N'CSE', N'Computer Science & Engineering' UNION ALL
    SELECT N'ECE', N'Electronics & Communication Engineering' UNION ALL
    SELECT N'MBA', N'Master of Business Administration'
)
INSERT INTO CMS.Departments (Code, Name, createdBy, logs)
SELECT ds.Code, ds.Name, N'anb', N'Initial department seed'
FROM DeptSeed ds
WHERE NOT EXISTS (SELECT 1 FROM CMS.Departments d WHERE d.Code = ds.Code AND d.isDeleted = 0);

DECLARE @DeptCseId INT = (SELECT DepartmentId FROM CMS.Departments WHERE Code = N'CSE' AND isDeleted = 0);
DECLARE @DeptEceId INT = (SELECT DepartmentId FROM CMS.Departments WHERE Code = N'ECE' AND isDeleted = 0);
DECLARE @DeptMbaId INT = (SELECT DepartmentId FROM CMS.Departments WHERE Code = N'MBA' AND isDeleted = 0);

;WITH ProgSeed (DepartmentId, Code, Name, [Level], DurationSemesters) AS (
    SELECT @DeptCseId, N'BTECH-CSE', N'B.Tech Computer Science & Engineering', 'UG', 8 UNION ALL
    SELECT @DeptEceId, N'BTECH-ECE', N'B.Tech Electronics & Communication',    'UG', 8 UNION ALL
    SELECT @DeptMbaId, N'MBA',       N'Master of Business Administration',     'PG', 4
)
INSERT INTO CMS.Programs (DepartmentId, Code, Name, [Level], DurationSemesters, GradeSchemeId, createdBy, logs)
SELECT ps.DepartmentId, ps.Code, ps.Name, ps.[Level], ps.DurationSemesters, @GradeSchemeId, N'anb', N'Initial program seed'
FROM ProgSeed ps
WHERE NOT EXISTS (SELECT 1 FROM CMS.Programs p WHERE p.Code = ps.Code AND p.isDeleted = 0);

DECLARE @ProgCseId INT = (SELECT ProgramId FROM CMS.Programs WHERE Code = N'BTECH-CSE' AND isDeleted = 0);
DECLARE @ProgMbaId INT = (SELECT ProgramId FROM CMS.Programs WHERE Code = N'MBA' AND isDeleted = 0);

;WITH CourseSeed (ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternal, MaxExternal, PassPct, IsElective) AS (
    SELECT @ProgCseId, 1, N'CS101', N'Programming in C & Data Structures', 4.0, 'Theory',    30.00, 70.00, 40.00, 0 UNION ALL
    SELECT @ProgCseId, 1, N'CS102', N'Digital Logic Design',               3.0, 'Theory',    30.00, 70.00, 40.00, 0 UNION ALL
    SELECT @ProgCseId, 1, N'CS103', N'Engineering Mathematics I',          4.0, 'Theory',    30.00, 70.00, 40.00, 0 UNION ALL
    SELECT @ProgCseId, 1, N'CS104L',N'Programming Lab',                    2.0, 'Lab',       50.00, 50.00, 40.00, 0 UNION ALL
    SELECT @ProgMbaId, 1, N'MB101', N'Principles of Management',           4.0, 'Theory',    30.00, 70.00, 40.00, 0 UNION ALL
    SELECT @ProgMbaId, 1, N'MB102', N'Financial Accounting',               4.0, 'Theory',    30.00, 70.00, 40.00, 0
)
INSERT INTO CMS.Courses (ProgramId, SemesterNo, Code, Name, Credits, CourseType, MaxInternalMarks, MaxExternalMarks, PassMarksPercent, IsElective, createdBy, logs)
SELECT cs.ProgramId, cs.SemesterNo, cs.Code, cs.Name, cs.Credits, cs.CourseType, cs.MaxInternal, cs.MaxExternal, cs.PassPct, cs.IsElective, N'anb', N'Initial course catalog seed'
FROM CourseSeed cs
WHERE NOT EXISTS (SELECT 1 FROM CMS.Courses c WHERE c.Code = cs.Code AND c.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE ProgramId = @ProgCseId AND AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
    INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, createdBy, logs)
    VALUES (@ProgCseId, @ActiveYearId, 1, N'A', 60, N'anb', N'Seed section CSE-1A');

IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE ProgramId = @ProgCseId AND AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND Name = N'B' AND isDeleted = 0)
    INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, createdBy, logs)
    VALUES (@ProgCseId, @ActiveYearId, 1, N'B', 60, N'anb', N'Seed section CSE-1B');

IF NOT EXISTS (SELECT 1 FROM CMS.Sections WHERE ProgramId = @ProgMbaId AND AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0)
    INSERT INTO CMS.Sections (ProgramId, AcademicYearId, SemesterNo, Name, Capacity, createdBy, logs)
    VALUES (@ProgMbaId, @ActiveYearId, 1, N'A', 60, N'anb', N'Seed section MBA-1A');

IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE ProgramId = @ProgCseId AND AdmissionYear = 2026 AND Name = N'BTECH-CSE-2026-30' AND isDeleted = 0)
    INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, createdBy, logs)
    VALUES (@ProgCseId, 2026, N'BTECH-CSE-2026-30', N'anb', N'Seed batch 2026');

IF NOT EXISTS (SELECT 1 FROM CMS.Batches WHERE ProgramId = @ProgMbaId AND AdmissionYear = 2026 AND Name = N'MBA-2026-28' AND isDeleted = 0)
    INSERT INTO CMS.Batches (ProgramId, AdmissionYear, Name, createdBy, logs)
    VALUES (@ProgMbaId, 2026, N'MBA-2026-28', N'anb', N'Seed MBA batch 2026');

;WITH HolidaySeed (HolidayDate, Title) AS (
    SELECT '2026-08-15', N'Independence Day' UNION ALL
    SELECT '2026-10-02', N'Gandhi Jayanti' UNION ALL
    SELECT '2027-01-26', N'Republic Day'
)
INSERT INTO CMS.Holidays (AcademicYearId, HolidayDate, Title, createdBy, logs)
SELECT @ActiveYearId, hs.HolidayDate, hs.Title, N'anb', N'Initial holiday calendar seed'
FROM HolidaySeed hs
WHERE NOT EXISTS (SELECT 1 FROM CMS.Holidays h WHERE h.AcademicYearId = @ActiveYearId AND h.HolidayDate = hs.HolidayDate AND h.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.InstitutionProfile WHERE isDeleted = 0)
BEGIN
    INSERT INTO CMS.InstitutionProfile (Name, Address, LogoPath, Email, Phone, Website, PrimaryColorHex, Settings, createdBy, logs)
    VALUES (
        N'AcademixOne Institute of Technology',
        N'100 Academic Knowledge Park, Bengaluru - 560100',
        N'/assets/img/logo.png',
        N'info@cms.edu.in',
        N'+91-80-22001100',
        N'https://www.cms.edu.in',
        '#1E3A5F',
        N'{"attendanceThresholdPercent":75.00,"attendanceEditWindowHours":24,"maxUploadSizeBytes":2097152,"dateFormat":"dd-MMM-yyyy","currencyCode":"INR","twoFactorRequiredRoles":["SuperAdmin","Accountant","ExamController"],"lockoutMaxAttempts":5,"lockoutDurationMinutes":15,"passwordMinLength":10,"passwordHistoryCount":5,"hallTicketRequireClearDues":true,"hallTicketRequireMinAttendance":true}',
        N'anb',
        N'Initial institution profile and policy settings'
    );
END

/* ============================================================================
   3. FACULTY & STAFF SEED
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeCode = N'EMP-001' AND isDeleted = 0)
    INSERT INTO CMS.Employees (EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender, DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status, createdBy, logs)
    VALUES (N'EMP-001', N'Dr. Meera', N'Nair', N'hod.cse@cms.edu.in', N'9845011101', '1979-04-12', 'Female', @DeptCseId, N'Professor & HOD', '2016-07-01', 15.0, 'Teaching', 'Active', N'anb', N'Seed HOD CSE');

IF NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeCode = N'EMP-002' AND isDeleted = 0)
    INSERT INTO CMS.Employees (EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender, DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status, createdBy, logs)
    VALUES (N'EMP-002', N'Arjun', N'Kulkarni', N'arjun.k@cms.edu.in', N'9845011102', '1988-09-20', 'Male', @DeptCseId, N'Assistant Professor', '2020-08-10', 7.5, 'Teaching', 'Active', N'anb', N'Seed faculty CSE');

IF NOT EXISTS (SELECT 1 FROM CMS.Employees WHERE EmployeeCode = N'EMP-003' AND isDeleted = 0)
    INSERT INTO CMS.Employees (EmployeeCode, FirstName, LastName, Email, Mobile, DOB, Gender, DepartmentId, Designation, JoiningDate, ExperienceYears, EmployeeType, Status, createdBy, logs)
    VALUES (N'EMP-003', N'Neha', N'Verma', N'accounts@cms.edu.in', N'9845011103', '1991-02-14', 'Female', @DeptMbaId, N'Senior Accountant', '2021-06-01', 6.0, 'NonTeaching', 'Active', N'anb', N'Seed accounts officer');

DECLARE @EmpHodId INT = (SELECT EmployeeId FROM CMS.Employees WHERE EmployeeCode = N'EMP-001' AND isDeleted = 0);
DECLARE @EmpFacId INT = (SELECT EmployeeId FROM CMS.Employees WHERE EmployeeCode = N'EMP-002' AND isDeleted = 0);
DECLARE @EmpAccId INT = (SELECT EmployeeId FROM CMS.Employees WHERE EmployeeCode = N'EMP-003' AND isDeleted = 0);

UPDATE CMS.Departments
SET HodEmployeeId = @EmpHodId, updatedBy = N'anb', updatedAt = SYSUTCDATETIME(), logs = N'Assigned HOD CSE'
WHERE DepartmentId = @DeptCseId AND HodEmployeeId IS NULL;

UPDATE CMS.Users SET LinkedEntityId = @EmpHodId WHERE UserName = N'hod.cse' AND LinkedEntityId IS NULL;
UPDATE CMS.Users SET LinkedEntityId = @EmpFacId WHERE UserName = N'fac.arjun' AND LinkedEntityId IS NULL;
UPDATE CMS.Users SET LinkedEntityId = @EmpAccId WHERE UserName = N'acc.neha' AND LinkedEntityId IS NULL;

IF NOT EXISTS (SELECT 1 FROM CMS.Qualifications WHERE EmployeeId = @EmpHodId AND Degree = N'Ph.D. Computer Science' AND isDeleted = 0)
    INSERT INTO CMS.Qualifications (EmployeeId, Degree, University, [Year], createdBy, logs)
    VALUES (@EmpHodId, N'Ph.D. Computer Science', N'IISc Bengaluru', 2014, N'anb', N'HOD qualification seed');

IF NOT EXISTS (SELECT 1 FROM CMS.Qualifications WHERE EmployeeId = @EmpFacId AND Degree = N'M.Tech Software Engineering' AND isDeleted = 0)
    INSERT INTO CMS.Qualifications (EmployeeId, Degree, University, [Year], createdBy, logs)
    VALUES (@EmpFacId, N'M.Tech Software Engineering', N'NIT Surathkal', 2018, N'anb', N'Faculty qualification seed');

DECLARE @SecCse1AId INT = (SELECT SectionId FROM CMS.Sections WHERE ProgramId = @ProgCseId AND AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND Name = N'A' AND isDeleted = 0);
DECLARE @CourseCs101Id INT = (SELECT CourseId FROM CMS.Courses WHERE Code = N'CS101' AND isDeleted = 0);
DECLARE @CourseCs102Id INT = (SELECT CourseId FROM CMS.Courses WHERE Code = N'CS102' AND isDeleted = 0);
DECLARE @CourseCs104Id INT = (SELECT CourseId FROM CMS.Courses WHERE Code = N'CS104L' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations WHERE CourseId = @CourseCs101Id AND SectionId = @SecCse1AId AND AcademicYearId = @ActiveYearId AND EmployeeId = @EmpFacId AND isDeleted = 0)
    INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, createdBy, logs)
    VALUES (@EmpFacId, @CourseCs101Id, @SecCse1AId, @ActiveYearId, 4, N'anb', N'Allocated CS101 to fac.arjun');

IF NOT EXISTS (SELECT 1 FROM CMS.SubjectAllocations WHERE CourseId = @CourseCs102Id AND SectionId = @SecCse1AId AND AcademicYearId = @ActiveYearId AND EmployeeId = @EmpHodId AND isDeleted = 0)
    INSERT INTO CMS.SubjectAllocations (EmployeeId, CourseId, SectionId, AcademicYearId, WeeklyHours, createdBy, logs)
    VALUES (@EmpHodId, @CourseCs102Id, @SecCse1AId, @ActiveYearId, 3, N'anb', N'Allocated CS102 to hod.cse');

;WITH LeaveTypeSeed (Code, Name, AnnualQuota) AS (
    SELECT N'CL', N'Casual Leave', 12.0 UNION ALL
    SELECT N'SL', N'Sick Leave',   10.0 UNION ALL
    SELECT N'EL', N'Earned Leave', 15.0
)
INSERT INTO CMS.LeaveTypes (Code, Name, AnnualQuota, createdBy, logs)
SELECT lts.Code, lts.Name, lts.AnnualQuota, N'anb', N'Initial leave type seed'
FROM LeaveTypeSeed lts
WHERE NOT EXISTS (SELECT 1 FROM CMS.LeaveTypes lt WHERE lt.Code = lts.Code AND lt.isDeleted = 0);

INSERT INTO CMS.LeaveBalances (EmployeeId, LeaveTypeId, AcademicYearId, Balance, createdBy, logs)
SELECT e.EmployeeId, lt.LeaveTypeId, @ActiveYearId, lt.AnnualQuota, N'anb', N'Opening annual leave balance'
FROM CMS.Employees e
CROSS JOIN CMS.LeaveTypes lt
WHERE e.isDeleted = 0 AND lt.isDeleted = 0
  AND NOT EXISTS (
      SELECT 1 FROM CMS.LeaveBalances lb
      WHERE lb.EmployeeId = e.EmployeeId AND lb.LeaveTypeId = lt.LeaveTypeId AND lb.AcademicYearId = @ActiveYearId AND lb.isDeleted = 0
  );

IF NOT EXISTS (SELECT 1 FROM CMS.FeedbackCycles WHERE AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND isDeleted = 0)
    INSERT INTO CMS.FeedbackCycles (AcademicYearId, SemesterNo, Name, StartDate, EndDate, IsActive, QuestionsJson, createdBy, logs)
    VALUES (
        @ActiveYearId, 1, N'Odd Sem 2026 Mid-Term Feedback', '2026-10-01', '2026-10-15', 1,
        N'[{"id":1,"text":"Clarity of concept explanation"},{"id":2,"text":"Punctuality and syllabus pacing"},{"id":3,"text":"Student doubt resolution"}]',
        N'anb', N'Initial feedback cycle seed'
    );

/* ============================================================================
   4. ADMISSIONS & SIS SAMPLE DATA
   ============================================================================ */

;WITH QuotaSeed (Category, Seats) AS (
    SELECT 'GEN', 60 UNION ALL
    SELECT 'OBC', 32 UNION ALL
    SELECT 'SC',  18 UNION ALL
    SELECT 'ST',  10
)
INSERT INTO CMS.Quotas (ProgramId, AcademicYearId, Category, Seats, createdBy, logs)
SELECT @ProgCseId, @ActiveYearId, qs.Category, qs.Seats, N'anb', N'BTECH-CSE 2026-27 seat quota'
FROM QuotaSeed qs
WHERE NOT EXISTS (SELECT 1 FROM CMS.Quotas q WHERE q.ProgramId = @ProgCseId AND q.AcademicYearId = @ActiveYearId AND q.Category = qs.Category AND q.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Applications WHERE ApplicationNo = N'APP-2026-000001' AND isDeleted = 0)
    INSERT INTO CMS.Applications (ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender, Email, Mobile, Category, GuardianName, GuardianMobile, Address, PreviousMarksPercent, EntranceScore, SourceChannel, Status, ConsentGivenOn, SubmittedOn, createdBy, logs)
    VALUES (N'APP-2026-000001', @ActiveYearId, @ProgCseId, N'Ananya', N'Sharma', '2008-05-14', 'Female', N'ananya.s@cms.edu.in', N'9880011223', 'GEN', N'Rajesh Sharma', N'9880011200', N'14 MG Road, Bengaluru', 93.40, 142.50, 'PublicWeb', 'Admitted', SYSUTCDATETIME(), SYSUTCDATETIME(), N'anb', N'Sample admitted application');

IF NOT EXISTS (SELECT 1 FROM CMS.Applications WHERE ApplicationNo = N'APP-2026-000002' AND isDeleted = 0)
    INSERT INTO CMS.Applications (ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender, Email, Mobile, Category, GuardianName, GuardianMobile, Address, PreviousMarksPercent, EntranceScore, SourceChannel, Status, ConsentGivenOn, SubmittedOn, createdBy, logs)
    VALUES (N'APP-2026-000002', @ActiveYearId, @ProgCseId, N'Rohan', N'Desai', '2008-08-22', 'Male', N'rohan.d@example.com', N'9880011224', 'OBC', N'Prakash Desai', N'9880011201', N'22 Indiranagar, Bengaluru', 88.20, 129.00, 'PublicWeb', 'Submitted', SYSUTCDATETIME(), SYSUTCDATETIME(), N'anb', N'Sample pending review application');

DECLARE @App1Id INT = (SELECT ApplicationId FROM CMS.Applications WHERE ApplicationNo = N'APP-2026-000001' AND isDeleted = 0);
DECLARE @BatchCseId INT = (SELECT BatchId FROM CMS.Batches WHERE ProgramId = @ProgCseId AND AdmissionYear = 2026 AND isDeleted = 0);
DECLARE @RegistrarUserId INT = (SELECT UserId FROM CMS.Users WHERE UserName = N'registrar' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.ApplicationStatusHistory WHERE ApplicationId = @App1Id)
    INSERT INTO CMS.ApplicationStatusHistory (ApplicationId, FromStatus, ToStatus, Remarks, ChangedBy, createdBy, logs)
    VALUES (@App1Id, 'Submitted', 'Admitted', N'Verified marksheets and seat confirmed', @RegistrarUserId, N'anb', N'Sample admission status log');

IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE EnrolmentNo = N'ENR-2026-000001' AND isDeleted = 0)
    INSERT INTO CMS.Students (EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address, ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, ApplicationId, AdmissionDate, ConsentGivenOn, createdBy, logs)
    VALUES (N'ENR-2026-000001', N'26CSE001', N'Ananya', N'Sharma', '2008-05-14', 'Female', N'ananya.s@cms.edu.in', N'9880011223', N'14 MG Road, Bengaluru', @ProgCseId, @BatchCseId, @SecCse1AId, 1, 'Active', @App1Id, '2026-07-15', SYSUTCDATETIME(), N'anb', N'Sample converted student 1');

IF NOT EXISTS (SELECT 1 FROM CMS.Students WHERE EnrolmentNo = N'ENR-2026-000002' AND isDeleted = 0)
    INSERT INTO CMS.Students (EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address, ProgramId, BatchId, SectionId, CurrentSemesterNo, Status, ApplicationId, AdmissionDate, ConsentGivenOn, createdBy, logs)
    VALUES (N'ENR-2026-000002', N'26CSE002', N'Vikram', N'Patel', '2008-11-03', 'Male', N'vikram.p@cms.edu.in', N'9880011225', N'45 Jayanagar, Bengaluru', @ProgCseId, @BatchCseId, @SecCse1AId, 1, 'Active', NULL, '2026-07-15', SYSUTCDATETIME(), N'anb', N'Sample student 2');

DECLARE @Stu1Id INT = (SELECT StudentId FROM CMS.Students WHERE EnrolmentNo = N'ENR-2026-000001' AND isDeleted = 0);
DECLARE @Stu2Id INT = (SELECT StudentId FROM CMS.Students WHERE EnrolmentNo = N'ENR-2026-000002' AND isDeleted = 0);
DECLARE @ParentUserId INT = (SELECT UserId FROM CMS.Users WHERE UserName = N'par.rajesh' AND isDeleted = 0);

UPDATE CMS.Applications SET ConvertedStudentId = @Stu1Id WHERE ApplicationId = @App1Id AND ConvertedStudentId IS NULL;
UPDATE CMS.Users SET LinkedEntityId = @Stu1Id WHERE UserName = N'stu.ananya' AND LinkedEntityId IS NULL;

IF NOT EXISTS (SELECT 1 FROM CMS.Guardians WHERE UserId = @ParentUserId AND isDeleted = 0)
    INSERT INTO CMS.Guardians (Name, Relation, Mobile, Email, Occupation, UserId, createdBy, logs)
    VALUES (N'Rajesh Sharma', 'Father', N'9880011200', N'rajesh.s@example.com', N'Engineer', @ParentUserId, N'anb', N'Sample parent guardian');

DECLARE @Guard1Id INT = (SELECT GuardianId FROM CMS.Guardians WHERE UserId = @ParentUserId AND isDeleted = 0);
UPDATE CMS.Users SET LinkedEntityId = @Guard1Id WHERE UserId = @ParentUserId AND LinkedEntityId IS NULL;

IF NOT EXISTS (SELECT 1 FROM CMS.StudentGuardians WHERE StudentId = @Stu1Id AND GuardianId = @Guard1Id)
    INSERT INTO CMS.StudentGuardians (StudentId, GuardianId, IsPrimary, createdBy, logs)
    VALUES (@Stu1Id, @Guard1Id, 1, N'anb', N'Linked Rajesh Sharma as primary guardian');

IF NOT EXISTS (SELECT 1 FROM CMS.StudentAcademicHistory WHERE StudentId = @Stu1Id AND Qualification = N'Class XII (CBSE)' AND isDeleted = 0)
    INSERT INTO CMS.StudentAcademicHistory (StudentId, Institution, Qualification, YearOfPassing, MarksPercent, createdBy, logs)
    VALUES (@Stu1Id, N'National Public School, Bengaluru', N'Class XII (CBSE)', 2026, 93.40, N'anb', N'Prior academic record');

INSERT INTO CMS.StudentEnrollments (StudentId, AcademicYearId, SemesterNo, SectionId, Status, createdBy, logs)
SELECT s.StudentId, @ActiveYearId, 1, @SecCse1AId, 'Enrolled', N'anb', N'Semester 1 enrollment seed'
FROM CMS.Students s
WHERE s.StudentId IN (@Stu1Id, @Stu2Id)
  AND NOT EXISTS (
      SELECT 1 FROM CMS.StudentEnrollments se
      WHERE se.StudentId = s.StudentId AND se.AcademicYearId = @ActiveYearId AND se.SemesterNo = 1 AND se.isDeleted = 0
  );

/* ============================================================================
   5. TIMETABLE & ATTENDANCE SEED
   ============================================================================ */

;WITH PeriodSeed (PeriodNo, StartTime, EndTime, IsBreak) AS (
    SELECT 1, '09:00:00', '09:55:00', 0 UNION ALL
    SELECT 2, '09:55:00', '10:50:00', 0 UNION ALL
    SELECT 3, '11:05:00', '12:00:00', 0 UNION ALL
    SELECT 4, '12:00:00', '12:55:00', 0 UNION ALL
    SELECT 5, '12:55:00', '13:45:00', 1 UNION ALL
    SELECT 6, '13:45:00', '14:40:00', 0 UNION ALL
    SELECT 7, '14:40:00', '15:35:00', 0 UNION ALL
    SELECT 8, '15:35:00', '16:30:00', 0
)
INSERT INTO CMS.Periods (PeriodNo, StartTime, EndTime, IsBreak, createdBy, logs)
SELECT ps.PeriodNo, ps.StartTime, ps.EndTime, ps.IsBreak, N'anb', N'Daily bell schedule seed'
FROM PeriodSeed ps
WHERE NOT EXISTS (SELECT 1 FROM CMS.Periods p WHERE p.PeriodNo = ps.PeriodNo AND p.isDeleted = 0);

;WITH RoomSeed (Code, Name, Capacity, RoomType) AS (
    SELECT N'LH-101',   N'Lecture Hall 101', 70, 'Class' UNION ALL
    SELECT N'LH-102',   N'Lecture Hall 102', 70, 'Class' UNION ALL
    SELECT N'CSE-LAB1', N'CS Programming Lab 1', 40, 'Lab'
)
INSERT INTO CMS.Rooms (Code, Name, Capacity, RoomType, createdBy, logs)
SELECT rs.Code, rs.Name, rs.Capacity, rs.RoomType, N'anb', N'Classroom & lab seed'
FROM RoomSeed rs
WHERE NOT EXISTS (SELECT 1 FROM CMS.Rooms r WHERE r.Code = rs.Code AND r.isDeleted = 0);

DECLARE @P1Id INT = (SELECT PeriodId FROM CMS.Periods WHERE PeriodNo = 1 AND isDeleted = 0);
DECLARE @P2Id INT = (SELECT PeriodId FROM CMS.Periods WHERE PeriodNo = 2 AND isDeleted = 0);
DECLARE @P6Id INT = (SELECT PeriodId FROM CMS.Periods WHERE PeriodNo = 6 AND isDeleted = 0);
DECLARE @Room101Id INT = (SELECT RoomId FROM CMS.Rooms WHERE Code = N'LH-101' AND isDeleted = 0);
DECLARE @Lab1Id INT = (SELECT RoomId FROM CMS.Rooms WHERE Code = N'CSE-LAB1' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE AcademicYearId = @ActiveYearId AND SectionId = @SecCse1AId AND [DayOfWeek] = 1 AND PeriodId = @P1Id AND isDeleted = 0)
    INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId, createdBy, logs)
    VALUES (@ActiveYearId, @SecCse1AId, 1, @P1Id, @CourseCs101Id, @EmpFacId, @Room101Id, N'anb', N'Mon P1 CS101');

IF NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE AcademicYearId = @ActiveYearId AND SectionId = @SecCse1AId AND [DayOfWeek] = 1 AND PeriodId = @P2Id AND isDeleted = 0)
    INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId, createdBy, logs)
    VALUES (@ActiveYearId, @SecCse1AId, 1, @P2Id, @CourseCs102Id, @EmpHodId, @Room101Id, N'anb', N'Mon P2 CS102');

IF NOT EXISTS (SELECT 1 FROM CMS.TimetableEntries WHERE AcademicYearId = @ActiveYearId AND SectionId = @SecCse1AId AND [DayOfWeek] = 1 AND PeriodId = @P6Id AND isDeleted = 0)
    INSERT INTO CMS.TimetableEntries (AcademicYearId, SectionId, [DayOfWeek], PeriodId, CourseId, EmployeeId, RoomId, createdBy, logs)
    VALUES (@ActiveYearId, @SecCse1AId, 1, @P6Id, @CourseCs104Id, @EmpFacId, @Lab1Id, N'anb', N'Mon P6 CS104L Lab');

DECLARE @TtEntry1Id INT = (SELECT EntryId FROM CMS.TimetableEntries WHERE AcademicYearId = @ActiveYearId AND SectionId = @SecCse1AId AND [DayOfWeek] = 1 AND PeriodId = @P1Id AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceSessions WHERE SectionId = @SecCse1AId AND CourseId = @CourseCs101Id AND PeriodId = @P1Id AND SessionDate = '2026-07-20' AND isDeleted = 0)
    INSERT INTO CMS.AttendanceSessions (AcademicYearId, SectionId, CourseId, EmployeeId, PeriodId, SessionDate, TimetableEntryId, IsLocked, createdBy, logs)
    VALUES (@ActiveYearId, @SecCse1AId, @CourseCs101Id, @EmpFacId, @P1Id, '2026-07-20', @TtEntry1Id, 1, N'anb', N'Sample attendance session');

DECLARE @AttSessId BIGINT = (SELECT SessionId FROM CMS.AttendanceSessions WHERE SectionId = @SecCse1AId AND CourseId = @CourseCs101Id AND PeriodId = @P1Id AND SessionDate = '2026-07-20' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails WHERE SessionId = @AttSessId AND StudentId = @Stu1Id)
    INSERT INTO CMS.AttendanceDetails (SessionId, StudentId, Status, createdBy, logs)
    VALUES (@AttSessId, @Stu1Id, 'P', N'anb', N'Sample present entry');

IF NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails WHERE SessionId = @AttSessId AND StudentId = @Stu2Id)
    INSERT INTO CMS.AttendanceDetails (SessionId, StudentId, Status, Remarks, createdBy, logs)
    VALUES (@AttSessId, @Stu2Id, 'A', N'Absent without prior leave', N'anb', N'Sample absent entry');

/* ============================================================================
   6. EXAMINATIONS SEED
   ============================================================================ */

;WITH ExamTypeSeed (Name, Category, WeightagePercent) AS (
    SELECT N'Internal Assessment', 'Internal',    30.00 UNION ALL
    SELECT N'End Semester Exam',   'SemesterEnd', 70.00
)
INSERT INTO CMS.ExamTypes (Name, Category, WeightagePercent, createdBy, logs)
SELECT ets.Name, ets.Category, ets.WeightagePercent, N'anb', N'Exam component seed'
FROM ExamTypeSeed ets
WHERE NOT EXISTS (SELECT 1 FROM CMS.ExamTypes et WHERE et.Name = ets.Name AND et.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Exams WHERE AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND ProgramId = @ProgCseId AND Name = N'BTECH-CSE Sem 1 End-Term 2026-27' AND isDeleted = 0)
    INSERT INTO CMS.Exams (AcademicYearId, SemesterNo, ProgramId, Name, Status, createdBy, logs)
    VALUES (@ActiveYearId, 1, @ProgCseId, N'BTECH-CSE Sem 1 End-Term 2026-27', 'Scheduled', N'anb', N'Sample exam cycle');

DECLARE @Exam1Id INT = (SELECT ExamId FROM CMS.Exams WHERE AcademicYearId = @ActiveYearId AND SemesterNo = 1 AND ProgramId = @ProgCseId AND isDeleted = 0);
DECLARE @ExamTypeEndId INT = (SELECT ExamTypeId FROM CMS.ExamTypes WHERE Category = 'SemesterEnd' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.ExamSchedules WHERE ExamId = @Exam1Id AND CourseId = @CourseCs101Id AND ExamTypeId = @ExamTypeEndId AND isDeleted = 0)
    INSERT INTO CMS.ExamSchedules (ExamId, CourseId, ExamTypeId, ExamDate, StartTime, EndTime, MaxMarks, RoomId, InvigilatorEmployeeId, createdBy, logs)
    VALUES (@Exam1Id, @CourseCs101Id, @ExamTypeEndId, '2026-12-10', '10:00:00', '13:00:00', 70.00, @Room101Id, @EmpFacId, N'anb', N'Sample exam schedule CS101');

/* ============================================================================
   7. COMMUNICATION SEED
   ============================================================================ */

;WITH TemplateSeed (Code, Channel, Subject, Body, DltTemplateId) AS (
    SELECT N'ATT_SHORTAGE',     'Email', N'Attendance Shortage Alert',       N'Dear {StudentName}, your attendance in {CourseName} is {Percent}%, below the required 75%.', NULL UNION ALL
    SELECT N'ATT_SHORTAGE',     'Sms',   NULL,                              N'CMS Alert: Your attendance in {CourseName} is {Percent}% (below 75%).', N'DLT_TMPL_ATT_001' UNION ALL
    SELECT N'FEE_DUE',          'Email', N'Fee Payment Reminder',           N'Dear {StudentName}, fee demand of INR {Amount} is due on {DueDate}.', NULL UNION ALL
    SELECT N'FEE_DUE',          'InApp', N'Fee Due Reminder',               N'Fee demand of INR {Amount} is due on {DueDate}.', NULL UNION ALL
    SELECT N'FEE_DUE',          'Sms',   NULL,                              N'CMS Fee Reminder: INR {Amount} due on {DueDate}.', N'DLT_TMPL_FEE_001' UNION ALL
    SELECT N'FEE_RECEIPT',      'Email', N'Fee Payment Receipt {ReceiptNo}',N'Thank you. Received INR {Amount} via {Mode}. Receipt No: {ReceiptNo}.', NULL UNION ALL
    SELECT N'OTP',              'Email', N'Your CMS Verification OTP',      N'Your one-time verification code is {Otp}. Valid for {Minutes} minutes.', NULL UNION ALL
    SELECT N'OTP',              'Sms',   NULL,                              N'Your CMS OTP is {Otp}. Valid for {Minutes} min. Do not share.', N'DLT_TMPL_OTP_001' UNION ALL
    SELECT N'APP_STATUS',       'Email', N'Application {ApplicationNo} Update', N'Your application {ApplicationNo} status is now {Status}.', NULL UNION ALL
    SELECT N'RESULT_PUBLISHED', 'InApp', N'Semester Results Published',     N'Results for {ExamName} have been published. SGPA: {Sgpa}.', NULL
)
INSERT INTO CMS.MessageTemplates (Code, Channel, Subject, Body, DltTemplateId, createdBy, logs)
SELECT ts.Code, ts.Channel, ts.Subject, ts.Body, ts.DltTemplateId, N'anb', N'Baseline notification template seed'
FROM TemplateSeed ts
WHERE NOT EXISTS (SELECT 1 FROM CMS.MessageTemplates mt WHERE mt.Code = ts.Code AND mt.Channel = ts.Channel AND mt.isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Notices WHERE Title = N'Welcome to Academic Year 2026-27' AND isDeleted = 0)
    INSERT INTO CMS.Notices (Title, Body, PublishOn, Status, createdBy, logs)
    VALUES (N'Welcome to Academic Year 2026-27', N'Classes for Odd Semester 2026-27 commence from 15-Jul-2026. All students must complete course registration.', '2026-07-01T09:00:00', 'Published', N'anb', N'Initial welcome notice');

DECLARE @Notice1Id INT = (SELECT NoticeId FROM CMS.Notices WHERE Title = N'Welcome to Academic Year 2026-27' AND isDeleted = 0);
IF NOT EXISTS (SELECT 1 FROM CMS.NoticeTargets WHERE NoticeId = @Notice1Id AND TargetType = 'All' AND isDeleted = 0)
    INSERT INTO CMS.NoticeTargets (NoticeId, TargetType, TargetId, createdBy, logs)
    VALUES (@Notice1Id, 'All', NULL, N'anb', N'Broadcast notice target');

IF NOT EXISTS (SELECT 1 FROM CMS.Events WHERE Title = N'Freshers Orientation Day 2026' AND isDeleted = 0)
    INSERT INTO CMS.Events (Title, [Description], StartOn, EndOn, Audience, createdBy, logs)
    VALUES (N'Freshers Orientation Day 2026', N'Main Auditorium orientation for 2026 intake batch', '2026-07-15T04:30:00', '2026-07-15T10:30:00', 'Students', N'anb', N'Sample campus event');

/* ============================================================================
   8. FEES & FINANCE SEED
   ============================================================================ */

;WITH FeeHeadSeed (Code, Name, HeadType) AS (
    SELECT N'TUITION',      N'Tuition Fee',        'Tuition'   UNION ALL
    SELECT N'EXAM',         N'Examination Fee',    'Exam'      UNION ALL
    SELECT N'HOSTEL',       N'Hostel & Mess Fee',  'Hostel'    UNION ALL
    SELECT N'TRANSPORT',    N'Bus Transport Fee',  'Transport' UNION ALL
    SELECT N'LIBRARY-FINE', N'Library Overdue Fine','Library'
)
INSERT INTO CMS.FeeHeads (Code, Name, HeadType, createdBy, logs)
SELECT fhs.Code, fhs.Name, fhs.HeadType, N'anb', N'Baseline fee head seed'
FROM FeeHeadSeed fhs
WHERE NOT EXISTS (SELECT 1 FROM CMS.FeeHeads fh WHERE fh.Code = fhs.Code AND fh.isDeleted = 0);

DECLARE @FhTuitionId INT = (SELECT FeeHeadId FROM CMS.FeeHeads WHERE Code = N'TUITION' AND isDeleted = 0);
DECLARE @FhExamId INT    = (SELECT FeeHeadId FROM CMS.FeeHeads WHERE Code = N'EXAM' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructures WHERE ProgramId = @ProgCseId AND AcademicYearId = @ActiveYearId AND YearNo = 1 AND Category = N'GEN' AND isDeleted = 0)
    INSERT INTO CMS.FeeStructures (ProgramId, AcademicYearId, YearNo, Category, Name, createdBy, logs)
    VALUES (@ProgCseId, @ActiveYearId, 1, N'GEN', N'BTECH-CSE Year 1 General Fee 2026-27', N'anb', N'Sample fee structure');

DECLARE @FeeStructId INT = (SELECT FeeStructureId FROM CMS.FeeStructures WHERE ProgramId = @ProgCseId AND AcademicYearId = @ActiveYearId AND YearNo = 1 AND Category = N'GEN' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructureDetails WHERE FeeStructureId = @FeeStructId AND FeeHeadId = @FhTuitionId AND Term = 1 AND isDeleted = 0)
    INSERT INTO CMS.FeeStructureDetails (FeeStructureId, FeeHeadId, Term, Amount, DueDate, createdBy, logs)
    VALUES (@FeeStructId, @FhTuitionId, 1, 75000.00, '2026-08-10', N'anb', N'Sem 1 tuition installment');

IF NOT EXISTS (SELECT 1 FROM CMS.FeeStructureDetails WHERE FeeStructureId = @FeeStructId AND FeeHeadId = @FhExamId AND Term = 1 AND isDeleted = 0)
    INSERT INTO CMS.FeeStructureDetails (FeeStructureId, FeeHeadId, Term, Amount, DueDate, createdBy, logs)
    VALUES (@FeeStructId, @FhExamId, 1, 2500.00, '2026-11-15', N'anb', N'Sem 1 exam fee');

DECLARE @FsdTuitionId INT = (SELECT FeeStructureDetailId FROM CMS.FeeStructureDetails WHERE FeeStructureId = @FeeStructId AND FeeHeadId = @FhTuitionId AND Term = 1 AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.LateFeeRules WHERE AcademicYearId = @ActiveYearId AND ProgramId = @ProgCseId AND FeeHeadId = @FhTuitionId AND isDeleted = 0)
    INSERT INTO CMS.LateFeeRules (AcademicYearId, ProgramId, FeeHeadId, GraceDays, CalculationType, RateValue, MaxCapAmount, IsActive, createdBy, logs)
    VALUES (@ActiveYearId, @ProgCseId, @FhTuitionId, 5, 'FixedPerDay', 50.00, 2500.00, 1, N'anb', N'Sample late fee rule');

IF NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands WHERE StudentId = @Stu1Id AND FeeHeadId = @FhTuitionId AND AcademicYearId = @ActiveYearId AND Term = 1 AND isDeleted = 0)
    INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, createdBy, logs)
    VALUES (@Stu1Id, @FsdTuitionId, @FhTuitionId, @ActiveYearId, 1, 'FeeStructure', 75000.00, 0.00, 0.00, 75000.00, '2026-08-10', 'Paid', N'anb', N'Sample paid tuition demand');

IF NOT EXISTS (SELECT 1 FROM CMS.StudentFeeDemands WHERE StudentId = @Stu2Id AND FeeHeadId = @FhTuitionId AND AcademicYearId = @ActiveYearId AND Term = 1 AND isDeleted = 0)
    INSERT INTO CMS.StudentFeeDemands (StudentId, FeeStructureDetailId, FeeHeadId, AcademicYearId, Term, SourceType, Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, Status, createdBy, logs)
    VALUES (@Stu2Id, @FsdTuitionId, @FhTuitionId, @ActiveYearId, 1, 'FeeStructure', 75000.00, 0.00, 0.00, 0.00, '2026-08-10', 'Pending', N'anb', N'Sample pending tuition demand');

DECLARE @DemandStu1Id BIGINT = (SELECT DemandId FROM CMS.StudentFeeDemands WHERE StudentId = @Stu1Id AND FeeHeadId = @FhTuitionId AND AcademicYearId = @ActiveYearId AND Term = 1 AND isDeleted = 0);
DECLARE @AccUserId INT = (SELECT UserId FROM CMS.Users WHERE UserName = N'acc.neha' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Payments WHERE ReceiptNo = N'RCP-2627-000001' AND isDeleted = 0)
    INSERT INTO CMS.Payments (ReceiptNo, StudentId, Mode, TotalAmount, PaymentDate, IdempotencyKey, Status, CollectedBy, createdBy, logs)
    VALUES (N'RCP-2627-000001', @Stu1Id, 'Online', 75000.00, '2026-07-18T10:30:00', N'SEED-PAY-2026-0001', 'Success', @AccUserId, N'anb', N'Sample online fee payment');

DECLARE @Pay1Id BIGINT = (SELECT PaymentId FROM CMS.Payments WHERE ReceiptNo = N'RCP-2627-000001' AND isDeleted = 0);
IF NOT EXISTS (SELECT 1 FROM CMS.PaymentDetails WHERE PaymentId = @Pay1Id AND DemandId = @DemandStu1Id)
    INSERT INTO CMS.PaymentDetails (PaymentId, DemandId, Amount, createdBy, logs)
    VALUES (@Pay1Id, @DemandStu1Id, 75000.00, N'anb', N'Allocated payment to tuition demand');

/* ============================================================================
   9. LIBRARY SEED
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM CMS.Books WHERE Isbn = N'978-0262046305' AND isDeleted = 0)
    INSERT INTO CMS.Books (Isbn, Title, Author, Publisher, Category, Edition, [Type], createdBy, logs)
    VALUES (N'978-0262046305', N'Introduction to Algorithms', N'Thomas H. Cormen', N'MIT Press', N'Computer Science', N'4th', 'Book', N'anb', N'Sample library book 1');

IF NOT EXISTS (SELECT 1 FROM CMS.Books WHERE Isbn = N'978-0131103627' AND isDeleted = 0)
    INSERT INTO CMS.Books (Isbn, Title, Author, Publisher, Category, Edition, [Type], createdBy, logs)
    VALUES (N'978-0131103627', N'The C Programming Language', N'Kernighan & Ritchie', N'Prentice Hall', N'Computer Science', N'2nd', 'Book', N'anb', N'Sample library book 2');

DECLARE @Book1Id INT = (SELECT BookId FROM CMS.Books WHERE Isbn = N'978-0262046305' AND isDeleted = 0);
DECLARE @Book2Id INT = (SELECT BookId FROM CMS.Books WHERE Isbn = N'978-0131103627' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.BookCopies WHERE Barcode = N'LIB-CS-0001' AND isDeleted = 0)
    INSERT INTO CMS.BookCopies (BookId, Barcode, RackLocation, Status, createdBy, logs)
    VALUES (@Book1Id, N'LIB-CS-0001', N'RACK-A1', 'Available', N'anb', N'Sample book copy 1');

IF NOT EXISTS (SELECT 1 FROM CMS.BookCopies WHERE Barcode = N'LIB-CS-0002' AND isDeleted = 0)
    INSERT INTO CMS.BookCopies (BookId, Barcode, RackLocation, Status, createdBy, logs)
    VALUES (@Book2Id, N'LIB-CS-0002', N'RACK-A2', 'Available', N'anb', N'Sample book copy 2');

IF NOT EXISTS (SELECT 1 FROM CMS.Members WHERE MemberType = 'Student' AND StudentId = @Stu1Id AND isDeleted = 0)
    INSERT INTO CMS.Members (MemberType, StudentId, BorrowLimit, createdBy, logs)
    VALUES ('Student', @Stu1Id, 4, N'anb', N'Library student member 1');

IF NOT EXISTS (SELECT 1 FROM CMS.Members WHERE MemberType = 'Faculty' AND EmployeeId = @EmpFacId AND isDeleted = 0)
    INSERT INTO CMS.Members (MemberType, EmployeeId, BorrowLimit, createdBy, logs)
    VALUES ('Faculty', @EmpFacId, 10, N'anb', N'Library faculty member 1');

/* ============================================================================
   10. HOSTEL & TRANSPORT SEED
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM CMS.Hostels WHERE Name = N'Girls Hostel B' AND isDeleted = 0)
    INSERT INTO CMS.Hostels (Name, Gender, createdBy, logs)
    VALUES (N'Girls Hostel B', 'Female', N'anb', N'Sample hostel');

DECLARE @HostelBId INT = (SELECT HostelId FROM CMS.Hostels WHERE Name = N'Girls Hostel B' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.HostelRooms WHERE HostelId = @HostelBId AND Block = N'B1' AND RoomNo = N'101' AND isDeleted = 0)
    INSERT INTO CMS.HostelRooms (HostelId, Block, RoomNo, BedCapacity, MonthlyFee, createdBy, logs)
    VALUES (@HostelBId, N'B1', N'101', 2, 4500.00, N'anb', N'Sample twin-sharing hostel room');

DECLARE @HostelRoom101Id INT = (SELECT RoomId FROM CMS.HostelRooms WHERE HostelId = @HostelBId AND Block = N'B1' AND RoomNo = N'101' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.HostelAllocations WHERE StudentId = @Stu1Id AND ToDate IS NULL AND isDeleted = 0)
    INSERT INTO CMS.HostelAllocations (StudentId, RoomId, FromDate, MessCharge, createdBy, logs)
    VALUES (@Stu1Id, @HostelRoom101Id, '2026-07-15', 3500.00, N'anb', N'Sample hostel allocation');

IF NOT EXISTS (SELECT 1 FROM CMS.Routes WHERE Name = N'Route 1 - City Center' AND isDeleted = 0)
    INSERT INTO CMS.Routes (Name, Fare, createdBy, logs)
    VALUES (N'Route 1 - City Center', 1800.00, N'anb', N'Sample bus route');

DECLARE @Route1Id INT = (SELECT RouteId FROM CMS.Routes WHERE Name = N'Route 1 - City Center' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Stops WHERE RouteId = @Route1Id AND Name = N'MG Road Metro' AND isDeleted = 0)
    INSERT INTO CMS.Stops (RouteId, Name, [Sequence], Fare, createdBy, logs)
    VALUES (@Route1Id, N'MG Road Metro', 1, 1500.00, N'anb', N'Sample bus stop 1');

IF NOT EXISTS (SELECT 1 FROM CMS.Stops WHERE RouteId = @Route1Id AND Name = N'Jayanagar 4th Block' AND isDeleted = 0)
    INSERT INTO CMS.Stops (RouteId, Name, [Sequence], Fare, createdBy, logs)
    VALUES (@Route1Id, N'Jayanagar 4th Block', 2, 1800.00, N'anb', N'Sample bus stop 2');

DECLARE @Stop2Id INT = (SELECT StopId FROM CMS.Stops WHERE RouteId = @Route1Id AND Name = N'Jayanagar 4th Block' AND isDeleted = 0);

IF NOT EXISTS (SELECT 1 FROM CMS.Vehicles WHERE RegNo = N'KA-01-CMS-1001' AND isDeleted = 0)
    INSERT INTO CMS.Vehicles (RegNo, Capacity, DriverName, DriverMobile, RouteId, createdBy, logs)
    VALUES (N'KA-01-CMS-1001', 45, N'Ramesh Gowda', N'9845099881', @Route1Id, N'anb', N'Sample college bus');

IF NOT EXISTS (SELECT 1 FROM CMS.TransportAllocations WHERE StudentId = @Stu2Id AND ToDate IS NULL AND isDeleted = 0)
    INSERT INTO CMS.TransportAllocations (StudentId, RouteId, StopId, FromDate, createdBy, logs)
    VALUES (@Stu2Id, @Route1Id, @Stop2Id, '2026-07-15', N'anb', N'Sample transport allocation');

/* ============================================================================
   11. INITIAL AUDIT ENTRY
   ============================================================================ */

IF NOT EXISTS (SELECT 1 FROM CMS.AuditLog WHERE Entity = N'Database' AND EntityId = N'CMS_SEED_V1')
    INSERT INTO CMS.AuditLog (Entity, EntityId, [Action], OldValue, NewValue, UserId, IpAddress, createdBy, logs)
    VALUES (N'Database', N'CMS_SEED_V1', 'Create', NULL, N'{"schema":"CMS","tables":97,"seededBy":"anb"}', NULL, N'127.0.0.1', N'anb', N'Initial CMS schema and sample data seed');

UPDATE ts
SET ts.CurrentValue = (SELECT COALESCE(COUNT(1), 0) FROM CMS.Payments p WHERE p.TenantId = 1 AND p.isDeleted = 0)
FROM CMS.TenantSequences ts
WHERE ts.TenantId = 1 AND ts.SequenceName = 'ReceiptNo'
  AND ts.CurrentValue < (SELECT COALESCE(COUNT(1), 0) FROM CMS.Payments p WHERE p.TenantId = 1 AND p.isDeleted = 0);

COMMIT TRANSACTION;
PRINT N'CMS sample data seed completed successfully.';
GO

/* ============================================================================
   12. LEAST-PRIVILEGE APPLICATION PERMISSIONS (cms_app)
   ============================================================================ */
IF DATABASE_PRINCIPAL_ID(N'cms_app') IS NOT NULL
BEGIN
    GRANT EXECUTE ON SCHEMA::CMS TO cms_app;
    PRINT N'Granted EXECUTE ON SCHEMA::CMS TO cms_app.';
END
ELSE
    PRINT N'Skipped GRANT EXECUTE: database principal [cms_app] not found (create login/user in target environment).';
GO
