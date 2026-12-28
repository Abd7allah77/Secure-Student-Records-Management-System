/* ============================================================================
   SRMS - MASTER INTEGRATION & SECURITY SCRIPT (Run on SecureStudentDB)
   ============================================================================ */

USE SecureStudentDB;
GO

CREATE OR ALTER FUNCTION dbo.fn_GetUserRole(@Username NVARCHAR(50))
RETURNS NVARCHAR(20)
AS
BEGIN
    DECLARE @Role NVARCHAR(20);
    SELECT @Role = [Role] FROM dbo.USERS WHERE Username = @Username;
    RETURN @Role;
END;
GO

CREATE OR ALTER FUNCTION dbo.fn_GetUserClearance(@Username NVARCHAR(50))
RETURNS INT
AS
BEGIN
    DECLARE @Clr INT;
    SELECT @Clr = ClearanceLevel FROM dbo.USERS WHERE Username = @Username;
    RETURN @Clr;
END;
GO

IF DATABASE_PRINCIPAL_ID(N'Admin') IS NULL CREATE ROLE [Admin];
IF DATABASE_PRINCIPAL_ID(N'Instructor') IS NULL CREATE ROLE [Instructor];
IF DATABASE_PRINCIPAL_ID(N'TA') IS NULL CREATE ROLE [TA];
IF DATABASE_PRINCIPAL_ID(N'Student') IS NULL CREATE ROLE [Student];
IF DATABASE_PRINCIPAL_ID(N'Guest') IS NULL CREATE ROLE [Guest];
GO

DENY INSERT, UPDATE, DELETE ON dbo.GRADES TO [Instructor], [TA], [Student], [Guest];
DENY INSERT, UPDATE, DELETE ON dbo.ATTENDANCE TO [Student], [Guest];
DENY SELECT ON dbo.GRADES TO [TA], [Student], [Guest];
DENY SELECT ON dbo.STUDENT TO [Guest];
DENY SELECT ON dbo.USERS TO [Instructor], [TA], [Student], [Guest];
GRANT SELECT ON dbo.COURSE TO [Admin], [Instructor], [TA], [Student], [Guest];
GO

IF OBJECT_ID(N'dbo.SECURITY_AUDIT_LOG', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.SECURITY_AUDIT_LOG
    (
        AuditID     INT IDENTITY(1,1) PRIMARY KEY,
        Username    NVARCHAR(50)  NOT NULL,
        UserRole    NVARCHAR(20)  NULL,
        Clearance   INT           NULL,
        ActionType  NVARCHAR(50)  NOT NULL,
        TargetObj   NVARCHAR(100) NOT NULL,
        Outcome     NVARCHAR(20)  NOT NULL,
        Details     NVARCHAR(500) NULL,
        EventTime   DATETIME2(0)  NOT NULL DEFAULT (SYSDATETIME())
    );
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_UpdateCoursePublicInfo
    @Username   NVARCHAR(50),
    @CourseID   INT,
    @PublicInfo NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @Clr  INT = dbo.fn_GetUserClearance(@Username);
    DECLARE @TargetLevel INT = 0;

    IF @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED: Unknown user.', 16, 1);
        RETURN;
    END

    IF @Clr > @TargetLevel
    BEGIN
        INSERT INTO dbo.SECURITY_AUDIT_LOG (Username, UserRole, Clearance, ActionType, TargetObj, Outcome, Details)
        VALUES (@Username, @Role, @Clr, N'UPDATE_COURSE', N'dbo.COURSE (Level 0)', N'BLOCKED_NWD',
                N'Bell-LaPadula No Write Down blocked Subject Level ' + CAST(@Clr AS NVARCHAR(5)) + N' from writing to Level 0.');

        RAISERROR(N'MLS BLOCKED (No Write Down - Bonus): Subject clearance (%d) cannot write to Unclassified object (Level 0).', 16, 1, @Clr);
        RETURN;
    END

    UPDATE dbo.COURSE SET PublicInfo = @PublicInfo WHERE CourseID = @CourseID;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ManageAttendance
    @Username  NVARCHAR(50),
    @StudentID INT,
    @CourseID  INT,
    @Status    BIT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) cannot edit attendance.', 16, 1, @Role);
        RETURN;
    END

    IF @Role = N'TA' AND NOT EXISTS (SELECT 1 FROM dbo.TA_COURSES WHERE Username = @Username AND CourseID = @CourseID)
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): TA is not assigned to this course.', 16, 1);
        RETURN;
    END

    INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status, DateRecorded)
    VALUES (@StudentID, @CourseID, @Status, SYSDATETIME());
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ViewAttendance
    @Username NVARCHAR(50),
    @CourseID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) cannot view all attendance records.', 16, 1, @Role);
        RETURN;
    END

    IF @Role = N'TA'
    BEGIN
        SELECT a.AttendanceID, a.StudentID, s.FullName, a.CourseID, c.CourseName, a.Status, a.DateRecorded
        FROM dbo.ATTENDANCE a
        JOIN dbo.STUDENT s ON s.StudentID = a.StudentID
        JOIN dbo.COURSE c ON c.CourseID = a.CourseID
        JOIN dbo.TA_COURSES tc ON tc.CourseID = a.CourseID AND tc.Username = @Username
        WHERE (@CourseID IS NULL OR a.CourseID = @CourseID);
    END
    ELSE
    BEGIN
        SELECT a.AttendanceID, a.StudentID, s.FullName, a.CourseID, c.CourseName, a.Status, a.DateRecorded
        FROM dbo.ATTENDANCE a
        JOIN dbo.STUDENT s ON s.StudentID = a.StudentID
        JOIN dbo.COURSE c ON c.CourseID = a.CourseID
        WHERE (@CourseID IS NULL OR a.CourseID = @CourseID);
    END
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Student_ViewMyGrades
    @Username NVARCHAR(50)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    IF @Role IS NULL OR @Role <> N'Student'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Students can view their own published grades.', 16, 1);
        RETURN;
    END

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        SELECT g.GradeID, c.CourseID, c.CourseName,
               COALESCE(CONVERT(DECIMAL(5,2), CONVERT(NVARCHAR(20), DecryptByKey(g.GradeValue_Encrypted))), g.GradeValue) AS GradeValue,
               g.DateEntered
        FROM dbo.GRADES g
        JOIN dbo.COURSE c ON c.CourseID = g.CourseID
        JOIN dbo.USER_STUDENT_MAP m ON m.StudentID = g.StudentID
        WHERE m.Username = @Username;
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Admin_GetAllUsers
    @AdminUsername NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_GetUserRole(@AdminUsername) <> N'Admin'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Admin role required.', 16, 1);
        RETURN;
    END

    SELECT Username, [Role], ClearanceLevel FROM dbo.USERS ORDER BY ClearanceLevel DESC, Username;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Admin_UpdateUserRole
    @AdminUsername  NVARCHAR(50),
    @TargetUsername NVARCHAR(50),
    @NewRole        NVARCHAR(20),
    @NewClearance   INT
AS
BEGIN
    SET NOCOUNT ON;
    IF dbo.fn_GetUserRole(@AdminUsername) <> N'Admin'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Admin role required.', 16, 1);
        RETURN;
    END

    UPDATE dbo.USERS
    SET [Role] = @NewRole, ClearanceLevel = @NewClearance
    WHERE Username = @TargetUsername;
END;
GO

GRANT EXECUTE ON dbo.sp_UpdateCoursePublicInfo TO [Admin], [Instructor], [TA], [Student], [Guest];
GRANT EXECUTE ON dbo.sp_ManageAttendance       TO [Admin], [Instructor], [TA];
GRANT EXECUTE ON dbo.sp_ViewAttendance         TO [Admin], [Instructor], [TA];
GRANT EXECUTE ON dbo.sp_Student_ViewMyGrades   TO [Student];
GRANT EXECUTE ON dbo.sp_Admin_GetAllUsers      TO [Admin];
GRANT EXECUTE ON dbo.sp_Admin_UpdateUserRole   TO [Admin];
GO
