/* ============================================================================
   AcademixOne CMS — 100-Student Multi-Role Test Data Seed (TenantId = 1)
   Idempotent script populating 100 students + linked records across every module
   (Admissions, Enrollments, Attendance, Exams/Marks, Fees/Payments, Library,
    Hostels, Transport, Domain-Scoped Grievances) for role testing.
   Run with QUOTED_IDENTIFIER ON (SSMS default or: sqlcmd -I).
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

EXEC sys.sp_set_session_context @key = N'IsPlatformContext', @value = 0;
EXEC sys.sp_set_session_context @key = N'TenantId', @value = 1;
GO

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @TenantId INT = 1;
    DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();

    DECLARE @YearId INT = (SELECT TOP 1 AcademicYearId FROM CMS.AcademicYears WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY IsActive DESC, AcademicYearId DESC);
    DECLARE @ProgCse INT = (SELECT TOP 1 ProgramId FROM CMS.Programs WHERE TenantId = @TenantId AND Code = 'BTECH-CSE' AND isDeleted = 0);
    DECLARE @ProgMba INT = COALESCE((SELECT TOP 1 ProgramId FROM CMS.Programs WHERE TenantId = @TenantId AND Code = 'MBA' AND isDeleted = 0), @ProgCse);
    DECLARE @BatchCse INT = (SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @TenantId AND ProgramId = @ProgCse AND isDeleted = 0);
    DECLARE @BatchMba INT = COALESCE((SELECT TOP 1 BatchId FROM CMS.Batches WHERE TenantId = @TenantId AND ProgramId = @ProgMba AND isDeleted = 0), @BatchCse);
    DECLARE @SecCseA INT = (SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @TenantId AND ProgramId = @ProgCse AND isDeleted = 0 ORDER BY SectionId);
    DECLARE @SecCseB INT = COALESCE((SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @TenantId AND ProgramId = @ProgCse AND SectionId <> @SecCseA AND isDeleted = 0 ORDER BY SectionId), @SecCseA);
    DECLARE @SecMbaA INT = COALESCE((SELECT TOP 1 SectionId FROM CMS.Sections WHERE TenantId = @TenantId AND ProgramId = @ProgMba AND isDeleted = 0), @SecCseA);

    DECLARE @CourseCse1 INT = (SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @TenantId AND ProgramId = @ProgCse AND isDeleted = 0 ORDER BY CourseId);
    DECLARE @CourseCse2 INT = COALESCE((SELECT TOP 1 CourseId FROM CMS.Courses WHERE TenantId = @TenantId AND ProgramId = @ProgCse AND CourseId <> @CourseCse1 AND isDeleted = 0 ORDER BY CourseId), @CourseCse1);
    DECLARE @EmpId INT = (SELECT TOP 1 EmployeeId FROM CMS.Employees WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY EmployeeId);
    DECLARE @Period1 INT = (SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @TenantId AND isBreak = 0 AND isDeleted = 0 ORDER BY PeriodNo);
    DECLARE @Period2 INT = COALESCE((SELECT TOP 1 PeriodId FROM CMS.Periods WHERE TenantId = @TenantId AND isBreak = 0 AND PeriodId <> @Period1 AND isDeleted = 0 ORDER BY PeriodNo), @Period1);
    DECLARE @RoomId INT = (SELECT TOP 1 RoomId FROM CMS.Rooms WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY RoomId);

    DECLARE @FeeHeadTuition INT = (SELECT TOP 1 FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @TenantId AND Code = 'TUITION' AND isDeleted = 0);
    DECLARE @FeeHeadExam INT = COALESCE((SELECT TOP 1 FeeHeadId FROM CMS.FeeHeads WHERE TenantId = @TenantId AND Code = 'EXAM' AND isDeleted = 0), @FeeHeadTuition);
    DECLARE @Exam1 INT = (SELECT TOP 1 ExamId FROM CMS.Exams WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY ExamId);
    DECLARE @ExamTypeInt INT = (SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @TenantId AND Category = 'Internal' AND isDeleted = 0);
    DECLARE @ExamTypeEnd INT = COALESCE((SELECT TOP 1 ExamTypeId FROM CMS.ExamTypes WHERE TenantId = @TenantId AND Category = 'SemesterEnd' AND isDeleted = 0), @ExamTypeInt);

    DECLARE @Hostel1 INT = (SELECT TOP 1 HostelId FROM CMS.Hostels WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY HostelId);
    DECLARE @Route1 INT = (SELECT TOP 1 RouteId FROM CMS.Routes WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY RouteId);
    DECLARE @Stop1 INT = (SELECT TOP 1 StopId FROM CMS.Stops WHERE TenantId = @TenantId AND RouteId = @Route1 AND isDeleted = 0 ORDER BY [Sequence]);
    DECLARE @Stop2 INT = COALESCE((SELECT TOP 1 StopId FROM CMS.Stops WHERE TenantId = @TenantId AND RouteId = @Route1 AND StopId <> @Stop1 AND isDeleted = 0 ORDER BY [Sequence]), @Stop1);
    DECLARE @Book1 INT = (SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @TenantId AND isDeleted = 0 ORDER BY BookId);
    DECLARE @Book2 INT = COALESCE((SELECT TOP 1 BookId FROM CMS.Books WHERE TenantId = @TenantId AND BookId <> @Book1 AND isDeleted = 0 ORDER BY BookId), @Book1);
    DECLARE @StuUserId INT = (SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @TenantId AND isDeleted = 0 AND UserName = 'stu.ananya');
    DECLARE @HodUserId INT = COALESCE((SELECT TOP 1 UserId FROM CMS.Users WHERE TenantId = @TenantId AND UserName = 'hod.cse'), @StuUserId);

    -- ------------------------------------------------------------------------
    -- 1. Generate 100 Students (26ENR0101 .. 26ENR0200) + Enrollments
    -- ------------------------------------------------------------------------
    ;WITH FirstNames AS (
        SELECT v.idx, v.fn FROM (VALUES
            (0,N'Aarav'),(1,N'Diya'),(2,N'Vivaan'),(3,N'Anika'),(4,N'Aditya'),
            (5,N'Kavya'),(6,N'Rohan'),(7,N'Sneha'),(8,N'Ishaan'),(9,N'Pooja')
        ) v(idx, fn)
    ),
    LastNames AS (
        SELECT v.idx, v.ln FROM (VALUES
            (0,N'Patel'),(1,N'Sharma'),(2,N'Kulkarni'),(3,N'Reddy'),(4,N'Nair'),
            (5,N'Verma'),(6,N'Joshi'),(7,N'Mehta'),(8,N'Desai'),(9,N'Iyer')
        ) v(idx, ln)
    ),
    Nums AS (
        SELECT TOP (100) ROW_NUMBER() OVER (ORDER BY a.object_id, b.object_id) AS n
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    )
    INSERT INTO CMS.Students (
        TenantId, EnrolmentNo, RollNo, FirstName, LastName, DOB, Gender, Email, Mobile, Address,
        ProgramId, BatchId, SectionId, CurrentSemesterNo, [Status], AdmissionDate, ConsentGivenOn,
        createdBy, createdAt, logs
    )
    SELECT
        @TenantId,
        CONCAT(N'26ENR', RIGHT(CONCAT(N'0000', 100 + n.n), 4)),
        CONCAT(CASE WHEN n.n <= 80 THEN N'CSE-' ELSE N'MBA-' END, RIGHT(CONCAT(N'000', n.n), 3)),
        f.fn,
        l.ln,
        DATEADD(DAY, -(n.n * 19), CAST('2007-06-15' AS DATE)),
        CASE WHEN n.n % 2 = 0 THEN 'Female' ELSE 'Male' END,
        CONCAT(N'student.', 100 + n.n, N'@academixone.edu.in'),
        CONCAT(N'98', RIGHT(CONCAT(N'00000000', 10000000 + n.n * 73), 8)),
        CONCAT(n.n, N' Campus Hostel / City Residency, Pune'),
        CASE WHEN n.n <= 80 THEN @ProgCse ELSE @ProgMba END,
        CASE WHEN n.n <= 80 THEN @BatchCse ELSE @BatchMba END,
        CASE WHEN n.n <= 40 THEN @SecCseA WHEN n.n <= 80 THEN @SecCseB ELSE @SecMbaA END,
        1,
        CASE WHEN n.n BETWEEN 96 AND 98 THEN 'Detained' WHEN n.n >= 99 THEN 'PassedOut' ELSE 'Active' END,
        CAST('2026-07-15' AS DATE),
        @Now,
        N'seed.script', @Now, N'100-student multi-role test seed'
    FROM Nums n
    JOIN FirstNames f ON f.idx = (n.n - 1) % 10
    JOIN LastNames l ON l.idx = ((n.n - 1) / 10) % 10
    WHERE NOT EXISTS (
        SELECT 1 FROM CMS.Students s
        WHERE s.TenantId = @TenantId AND s.EnrolmentNo = CONCAT(N'26ENR', RIGHT(CONCAT(N'0000', 100 + n.n), 4)) AND s.isDeleted = 0
    );

    -- Enrollments for newly seeded students
    INSERT INTO CMS.StudentEnrollments (TenantId, StudentId, AcademicYearId, SemesterNo, SectionId, [Status], createdBy, createdAt, logs)
    SELECT @TenantId, s.StudentId, @YearId, s.CurrentSemesterNo, COALESCE(s.SectionId, @SecCseA), 'Enrolled', N'seed.script', @Now, N'Seed enrollment'
    FROM CMS.Students s
    WHERE s.TenantId = @TenantId AND s.EnrolmentNo LIKE N'26ENR0[12]%' AND s.isDeleted = 0
      AND NOT EXISTS (
          SELECT 1 FROM CMS.StudentEnrollments e
          WHERE e.TenantId = @TenantId AND e.StudentId = s.StudentId AND e.AcademicYearId = @YearId AND e.SemesterNo = s.CurrentSemesterNo AND e.isDeleted = 0
      );

    -- ------------------------------------------------------------------------
    -- 2. Admissions Applications (10 across workflow states for RG / SA / MG)
    -- ------------------------------------------------------------------------
    ;WITH AppNums AS (SELECT v.n, v.st FROM (VALUES
        (1,'PaymentPending'),(2,'PaymentPending'),(3,'Submitted'),(4,'Submitted'),(5,'Submitted'),
        (6,'Verified'),(7,'Verified'),(8,'Shortlisted'),(9,'Shortlisted'),(10,'Rejected')
    ) v(n, st))
    INSERT INTO CMS.Applications (
        TenantId, ApplicationNo, AcademicYearId, ProgramId, FirstName, LastName, DOB, Gender,
        Email, Mobile, Category, GuardianName, GuardianMobile, Address,
        PreviousMarksPercent, EntranceScore, [Status], ConsentGivenOn, SubmittedOn, createdBy, createdAt, logs
    )
    SELECT
        @TenantId, CONCAT(N'APP-2026-SEED', RIGHT(CONCAT(N'00', a.n), 2)),
        @YearId, CASE WHEN a.n <= 7 THEN @ProgCse ELSE @ProgMba END,
        CONCAT(N'Applicant', a.n), N'Deshmukh', '2007-04-10', CASE WHEN a.n % 2 = 0 THEN 'Female' ELSE 'Male' END,
        CONCAT(N'applicant.seed', a.n, N'@example.com'), CONCAT(N'97100000', RIGHT(CONCAT(N'00', a.n), 2)),
        CASE WHEN a.n % 3 = 0 THEN 'OBC' ELSE 'General' END,
        N'Ramesh Deshmukh', N'9710009900', N'Pune, Maharashtra',
        78.50 + a.n * 1.4, 72.00 + a.n * 1.8, a.st, @Now,
        CASE WHEN a.st = 'PaymentPending' THEN NULL ELSE @Now END, N'seed.script', @Now, N'Seed admission app'
    FROM AppNums a
    WHERE NOT EXISTS (
        SELECT 1 FROM CMS.Applications x WHERE x.TenantId = @TenantId AND x.ApplicationNo = CONCAT(N'APP-2026-SEED', RIGHT(CONCAT(N'00', a.n), 2))
    );

    -- ------------------------------------------------------------------------
    -- 3. Attendance Sessions & Details (includes deliberate <75% shortage rows)
    -- ------------------------------------------------------------------------
    IF @EmpId IS NOT NULL AND @Period1 IS NOT NULL AND @CourseCse1 IS NOT NULL
    BEGIN
        DECLARE @d INT = 1;
        WHILE @d <= 6
        BEGIN
            DECLARE @SessDate DATE = DATEADD(DAY, -@d, CAST(@Now AS DATE));
            DECLARE @SessId BIGINT = NULL;
            SELECT @SessId = SessionId FROM CMS.AttendanceSessions
            WHERE TenantId = @TenantId AND SectionId = @SecCseA AND CourseId = @CourseCse1 AND PeriodId = @Period1 AND SessionDate = @SessDate AND isDeleted = 0;

            IF @SessId IS NULL
            BEGIN
                INSERT INTO CMS.AttendanceSessions (TenantId, AcademicYearId, SectionId, CourseId, EmployeeId, PeriodId, SessionDate, createdBy, createdAt, logs)
                VALUES (@TenantId, @YearId, @SecCseA, @CourseCse1, @EmpId, @Period1, @SessDate, N'seed.script', @Now, N'Seed attendance session');
                SET @SessId = SCOPE_IDENTITY();
            END

            INSERT INTO CMS.AttendanceDetails (TenantId, SessionId, StudentId, [Status], createdBy, createdAt)
            SELECT
                @TenantId, @SessId, s.StudentId,
                CASE WHEN (s.StudentId % 5 = 0 AND @d <= 3) THEN 'A'
                     WHEN (s.StudentId % 11 = 0 AND @d = 1) THEN 'L'
                     ELSE 'P' END,
                N'seed.script', @Now
            FROM CMS.Students s
            WHERE s.TenantId = @TenantId AND s.SectionId = @SecCseA AND s.isDeleted = 0
              AND NOT EXISTS (SELECT 1 FROM CMS.AttendanceDetails ad WHERE ad.SessionId = @SessId AND ad.StudentId = s.StudentId AND ad.isDeleted = 0);

            SET @d += 1;
        END
    END

    -- ------------------------------------------------------------------------
    -- 4. Fees: Tuition & Exam Demands for all 100 students + Sample Payments
    -- ------------------------------------------------------------------------
    IF @FeeHeadTuition IS NOT NULL
    BEGIN
        INSERT INTO CMS.StudentFeeDemands (
            TenantId, StudentId, FeeHeadId, AcademicYearId, Term, SourceType,
            Amount, ConcessionAmount, LateFee, PaidAmount, DueDate, [Status], createdBy, createdAt, logs
        )
        SELECT
            @TenantId, s.StudentId, @FeeHeadTuition, @YearId, 1, 'FeeStructure',
            75000.00, 0, CASE WHEN s.StudentId % 6 = 0 THEN 500.00 ELSE 0 END,
            CASE WHEN s.StudentId % 3 = 0 THEN 75000.00 ELSE 0 END,
            CASE WHEN s.StudentId % 6 = 0 THEN DATEADD(DAY, -15, CAST(@Now AS DATE)) ELSE DATEADD(DAY, 30, CAST(@Now AS DATE)) END,
            CASE WHEN s.StudentId % 3 = 0 THEN 'Paid' ELSE 'Pending' END,
            N'seed.script', @Now, N'Seed tuition demand'
        FROM CMS.Students s
        WHERE s.TenantId = @TenantId AND s.EnrolmentNo LIKE N'26ENR0[12]%' AND s.isDeleted = 0
          AND NOT EXISTS (
              SELECT 1 FROM CMS.StudentFeeDemands d WHERE d.TenantId = @TenantId AND d.StudentId = s.StudentId AND d.FeeHeadId = @FeeHeadTuition AND d.AcademicYearId = @YearId AND d.isDeleted = 0
          );
    END

    -- ------------------------------------------------------------------------
    -- 5. Exams & Marks (100 student marks on ExamId=1 CourseId=1 so EXC can test)
    -- ------------------------------------------------------------------------
    IF @Exam1 IS NOT NULL AND @CourseCse1 IS NOT NULL AND @ExamTypeEnd IS NOT NULL
    BEGIN
        INSERT INTO CMS.Marks (
            TenantId, ExamId, CourseId, ExamTypeId, StudentId, MarksObtained,
            IsAbsent, IsMalpractice, IsLocked, EnteredBy, EnteredOn, ApprovedBy, ApprovedOn,
            createdBy, createdAt, logs
        )
        SELECT
            @TenantId, @Exam1, @CourseCse1, @ExamTypeEnd, s.StudentId,
            CASE WHEN s.StudentId % 25 = 0 THEN NULL ELSE CAST(42 + (s.StudentId * 7) % 54 AS DECIMAL(5,2)) END,
            CASE WHEN s.StudentId % 25 = 0 THEN 1 ELSE 0 END,
            0, 1, 1, @Now, 1, @Now, N'seed.script', @Now, N'Seed approved marks'
        FROM CMS.Students s
        WHERE s.TenantId = @TenantId AND s.ProgramId = @ProgCse AND s.isDeleted = 0
          AND NOT EXISTS (
              SELECT 1 FROM CMS.Marks m
              WHERE m.TenantId = @TenantId AND m.ExamId = @Exam1 AND m.CourseId = @CourseCse1 AND m.ExamTypeId = @ExamTypeEnd AND m.StudentId = s.StudentId AND m.isDeleted = 0
          );
    END

    -- ------------------------------------------------------------------------
    -- 6. Hostel Rooms & 25 Allocations + 25 Transport Allocations (WRD)
    -- ------------------------------------------------------------------------
    IF @Hostel1 IS NOT NULL
    BEGIN
        DECLARE @r INT = 102;
        WHILE @r <= 115
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM CMS.HostelRooms WHERE TenantId = @TenantId AND HostelId = @Hostel1 AND RoomNo = CAST(@r AS NVARCHAR(20)) AND isDeleted = 0)
            BEGIN
                INSERT INTO CMS.HostelRooms (TenantId, HostelId, Block, RoomNo, BedCapacity, MonthlyFee, createdBy, createdAt)
                VALUES (@TenantId, @Hostel1, N'A', CAST(@r AS NVARCHAR(20)), 2, 4500.00, N'seed.script', @Now);
            END
            SET @r += 1;
        END

        ;WITH StuHostel AS (
            SELECT TOP 25 StudentId, ROW_NUMBER() OVER (ORDER BY StudentId) AS rn
            FROM CMS.Students WHERE TenantId = @TenantId AND EnrolmentNo LIKE N'26ENR01%' AND isDeleted = 0
        ),
        RoomsAvail AS (
            SELECT RoomId, ROW_NUMBER() OVER (ORDER BY RoomId) AS rn
            FROM CMS.HostelRooms WHERE TenantId = @TenantId AND HostelId = @Hostel1 AND RoomNo >= N'102' AND isDeleted = 0
        )
        INSERT INTO CMS.HostelAllocations (TenantId, StudentId, RoomId, FromDate, MessCharge, createdBy, createdAt, logs)
        SELECT @TenantId, sh.StudentId, ra.RoomId, CAST('2026-08-01' AS DATE), 2500.00, N'seed.script', @Now, N'Seed hostel allocation'
        FROM StuHostel sh
        JOIN RoomsAvail ra ON ra.rn = ((sh.rn - 1) / 2) + 1
        WHERE NOT EXISTS (SELECT 1 FROM CMS.HostelAllocations ha WHERE ha.TenantId = @TenantId AND ha.StudentId = sh.StudentId AND ha.ToDate IS NULL AND ha.isDeleted = 0);
    END

    IF @Route1 IS NOT NULL AND @Stop1 IS NOT NULL
    BEGIN
        INSERT INTO CMS.TransportAllocations (TenantId, StudentId, RouteId, StopId, FromDate, createdBy, createdAt, logs)
        SELECT TOP 25 @TenantId, s.StudentId, @Route1, CASE WHEN s.StudentId % 2 = 0 THEN @Stop1 ELSE @Stop2 END, CAST('2026-08-01' AS DATE), N'seed.script', @Now, N'Seed transport pass'
        FROM CMS.Students s
        WHERE s.TenantId = @TenantId AND s.EnrolmentNo LIKE N'26ENR01[3-9]%' AND s.isDeleted = 0
          AND NOT EXISTS (SELECT 1 FROM CMS.TransportAllocations ta WHERE ta.TenantId = @TenantId AND ta.StudentId = s.StudentId AND ta.ToDate IS NULL AND ta.isDeleted = 0);
    END

    -- ------------------------------------------------------------------------
    -- 7. Library Members, BookCopies, Issues & Reservations (LIB)
    -- ------------------------------------------------------------------------
    INSERT INTO CMS.Members (TenantId, MemberType, StudentId, BorrowLimit, createdBy, createdAt)
    SELECT @TenantId, 'Student', s.StudentId, 4, N'seed.script', @Now
    FROM CMS.Students s
    WHERE s.TenantId = @TenantId AND s.EnrolmentNo LIKE N'26ENR0[12]%' AND s.isDeleted = 0
      AND NOT EXISTS (SELECT 1 FROM CMS.Members m WHERE m.TenantId = @TenantId AND m.StudentId = s.StudentId AND m.isDeleted = 0);

    IF @Book1 IS NOT NULL
    BEGIN
        DECLARE @c INT = 1;
        WHILE @c <= 20
        BEGIN
            DECLARE @bc NVARCHAR(50) = CONCAT(N'LIB-SEED-', RIGHT(CONCAT(N'000', @c), 4));
            IF NOT EXISTS (SELECT 1 FROM CMS.BookCopies WHERE TenantId = @TenantId AND Barcode = @bc AND isDeleted = 0)
            BEGIN
                INSERT INTO CMS.BookCopies (TenantId, BookId, Barcode, RackLocation, [Status], createdBy, createdAt)
                VALUES (@TenantId, CASE WHEN @c % 2 = 0 THEN @Book2 ELSE @Book1 END, @bc, CONCAT(N'RACK-', ((@c - 1) % 4) + 1), 'Available', N'seed.script', @Now);
            END
            SET @c += 1;
        END

        ;WITH SeedCopies AS (
            SELECT TOP 10 CopyId, ROW_NUMBER() OVER (ORDER BY CopyId) AS rn
            FROM CMS.BookCopies WHERE TenantId = @TenantId AND Barcode LIKE N'LIB-SEED-%' AND [Status] = 'Available' AND isDeleted = 0
        ),
        SeedMembers AS (
            SELECT TOP 10 MemberId, ROW_NUMBER() OVER (ORDER BY MemberId DESC) AS rn
            FROM CMS.Members WHERE TenantId = @TenantId AND MemberType = 'Student' AND isDeleted = 0
        )
        INSERT INTO CMS.Issues (TenantId, CopyId, MemberId, IssueDate, DueDate, RenewCount, createdBy, createdAt)
        SELECT @TenantId, sc.CopyId, sm.MemberId, DATEADD(DAY, -10, CAST(@Now AS DATE)),
               CASE WHEN sc.rn <= 4 THEN DATEADD(DAY, -2, CAST(@Now AS DATE)) ELSE DATEADD(DAY, 7, CAST(@Now AS DATE)) END,
               0, N'seed.script', @Now
        FROM SeedCopies sc
        JOIN SeedMembers sm ON sm.rn = sc.rn
        WHERE NOT EXISTS (SELECT 1 FROM CMS.Issues i WHERE i.TenantId = @TenantId AND i.CopyId = sc.CopyId AND i.ReturnDate IS NULL AND i.isDeleted = 0);

        UPDATE bc SET [Status] = 'Issued'
        FROM CMS.BookCopies bc
        JOIN CMS.Issues i ON i.CopyId = bc.CopyId AND i.ReturnDate IS NULL AND i.isDeleted = 0
        WHERE bc.TenantId = @TenantId AND bc.[Status] = 'Available';
    END

    -- ------------------------------------------------------------------------
    -- 8. Role-Scoped Grievance Tickets (1 per domain for testing isolation)
    -- ------------------------------------------------------------------------
    IF @StuUserId IS NOT NULL
    BEGIN
        ;WITH Tickets AS (SELECT v.n, v.cat, v.subj, v.prio FROM (VALUES
            (1,'Hostel',      N'Block A ceiling fan noise in Room 102',      'Medium'),
            (2,'Transport',   N'Route 1 pickup timing delay at MG Road',     'Low'),
            (3,'Library',     N'Need 5 more copies of Operating Systems',    'Medium'),
            (4,'Fees',        N'Scholarship concession adjustment pending',  'High'),
            (5,'Examination', N'Practical lab schedule clash in Sem 1',      'High'),
            (6,'Academic',    N'Elective registration clarification',        'Low')
        ) v(n, cat, subj, prio))
        INSERT INTO CMS.Grievances (
            TenantId, TicketNo, RaisedByUserId, Category, Subject, [Description], Priority, [Status], createdBy, createdAt, logs
        )
        SELECT
            @TenantId,
            CONCAT(N'GRV-1-SEED-', RIGHT(CONCAT(N'000', t.n), 3)),
            @StuUserId, t.cat, t.subj, CONCAT(t.subj, N' — seeded for domain role verification.'),
            t.prio, 'Open', N'stu.ananya', @Now, N'Seed domain grievance'
        FROM Tickets t
        WHERE NOT EXISTS (
            SELECT 1 FROM CMS.Grievances g WHERE g.TenantId = @TenantId AND g.TicketNo = CONCAT(N'GRV-1-SEED-', RIGHT(CONCAT(N'000', t.n), 3))
        );
    END

    COMMIT TRANSACTION;
    SELECT
        (SELECT COUNT(*) FROM CMS.Students WHERE TenantId = @TenantId AND isDeleted = 0) AS TotalStudents,
        (SELECT COUNT(*) FROM CMS.Applications WHERE TenantId = @TenantId AND isDeleted = 0) AS TotalApplications,
        (SELECT COUNT(*) FROM CMS.StudentFeeDemands WHERE TenantId = @TenantId AND isDeleted = 0) AS TotalFeeDemands,
        (SELECT COUNT(*) FROM CMS.Marks WHERE TenantId = @TenantId AND isDeleted = 0) AS TotalMarks,
        (SELECT COUNT(*) FROM CMS.HostelAllocations WHERE TenantId = @TenantId AND ToDate IS NULL AND isDeleted = 0) AS ActiveHostelAllocations,
        (SELECT COUNT(*) FROM CMS.TransportAllocations WHERE TenantId = @TenantId AND ToDate IS NULL AND isDeleted = 0) AS ActiveTransportPasses,
        (SELECT COUNT(*) FROM CMS.Issues WHERE TenantId = @TenantId AND ReturnDate IS NULL AND isDeleted = 0) AS ActiveLibraryIssues,
        (SELECT COUNT(*) FROM CMS.Grievances WHERE TenantId = @TenantId AND isDeleted = 0) AS TotalGrievances;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
