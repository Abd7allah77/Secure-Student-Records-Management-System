/* ============================================================================
   SRMS - Part A: Access Control (RBAC)
   Database: SecureStudentDB
   Description:
     - Creates SQL Server database roles: Admin, Instructor, TA, Student, Guest
     - Applies GRANT, REVOKE, DENY permissions per the Security Matrix
     - Implements role-verifying stored procedures for every operation
   ============================================================================ */

USE SecureStudentDB;
GO

/* ----------------------------------------------------------------------------
   1. CREATE SQL ROLES
   ---------------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'Admin') IS NULL      CREATE ROLE [Admin];
IF DATABASE_PRINCIPAL_ID(N'Instructor') IS NULL CREATE ROLE [Instructor];
IF DATABASE_PRINCIPAL_ID(N'TA') IS NULL         CREATE ROLE [TA];
IF DATABASE_PRINCIPAL_ID(N'Student') IS NULL    CREATE ROLE [Student];
IF DATABASE_PRINCIPAL_ID(N'Guest') IS NULL      CREATE ROLE [Guest];
GO

/* ----------------------------------------------------------------------------
   2. TABLE-LEVEL PERMISSIONS (GRANT / REVOKE / DENY)
   ---------------------------------------------------------------------------- */

-- Revoke any broad default permissions from public/Guest
REVOKE SELECT, INSERT, UPDATE, DELETE ON dbo.STUDENT    FROM [Guest];
REVOKE SELECT, INSERT, UPDATE, DELETE ON dbo.INSTRUCTOR FROM [Guest];
REVOKE SELECT, INSERT, UPDATE, DELETE ON dbo.GRADES     FROM [Guest];
REVOKE SELECT, INSERT, UPDATE, DELETE ON dbo.ATTENDANCE FROM [Guest];
REVOKE SELECT, INSERT, UPDATE, DELETE ON dbo.USERS      FROM [Guest];

-- Explicit DENY for Guest on sensitive tables
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.STUDENT    TO [Guest];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.INSTRUCTOR TO [Guest];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.GRADES     TO [Guest];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.ATTENDANCE TO [Guest];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.USERS      TO [Guest];

-- Guest: View public course info only
GRANT SELECT (CourseID, CourseName, PublicInfo) ON dbo.COURSE TO [Guest];

-- Student: View public course info; no direct write on any table; no grades access
GRANT SELECT (CourseID, CourseName, Description, PublicInfo) ON dbo.COURSE TO [Student];
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.GRADES TO [Student];
DENY  INSERT, UPDATE, DELETE ON dbo.STUDENT    TO [Student];
DENY  INSERT, UPDATE, DELETE ON dbo.ATTENDANCE TO [Student];
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.USERS TO [Student];

-- TA: View/Edit attendance, view/edit own profile, view public course info; NO grades
GRANT SELECT (CourseID, CourseName, Description, PublicInfo) ON dbo.COURSE TO [TA];
GRANT SELECT, INSERT, UPDATE ON dbo.ATTENDANCE TO [TA];
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.GRADES TO [TA];
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.USERS  TO [TA];

-- Instructor: View/Edit grades, view/edit attendance, view/edit own profile, view courses
GRANT SELECT (CourseID, CourseName, Description, PublicInfo) ON dbo.COURSE TO [Instructor];
GRANT SELECT, INSERT, UPDATE ON dbo.GRADES     TO [Instructor];
GRANT SELECT, INSERT, UPDATE ON dbo.ATTENDANCE TO [Instructor];
DENY  SELECT, INSERT, UPDATE, DELETE ON dbo.USERS TO [Instructor];

-- Admin: Full control including Manage Users
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.STUDENT    TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.INSTRUCTOR TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.COURSE     TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.GRADES     TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.ATTENDANCE TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.USERS      TO [Admin];
GO

/* ----------------------------------------------------------------------------
   3. ROLE-VERIFICATION HELPER FUNCTION
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.fn_GetUserRole', N'FN') IS NOT NULL
    DROP FUNCTION dbo.fn_GetUserRole;
GO

CREATE FUNCTION dbo.fn_GetUserRole (@Username NVARCHAR(50))
RETURNS NVARCHAR(20)
AS
BEGIN
    DECLARE @Role NVARCHAR(20);
    SELECT @Role = [Role]
    FROM dbo.USERS
    WHERE Username = @Username;
    RETURN @Role;
END;
GO

/* ----------------------------------------------------------------------------
   4. ROLE-VERIFYING STORED PROCEDURES (Every operation checks user's role)
   ---------------------------------------------------------------------------- */

-- 4.1 View Own Profile (Allowed: Admin, Instructor, TA, Student | Denied: Guest)
IF OBJECT_ID(N'dbo.sp_ViewOwnProfile', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_ViewOwnProfile;
GO
CREATE PROCEDURE dbo.sp_ViewOwnProfile
    @Username NVARCHAR(50),
    @Email    NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Your role (%s) cannot view profiles.', 16, 1, @Role);
        RETURN;
    END

    IF @Role = N'Student'
        SELECT StudentID, FullName, Email, Phone, DOB, Department, ClearanceLevel
        FROM dbo.STUDENT WHERE Email = @Email;
    ELSE
        SELECT InstructorID, FullName, Email, ClearanceLevel
        FROM dbo.INSTRUCTOR WHERE Email = @Email;
END;
GO

-- 4.2 Edit Own Profile (Allowed: Admin, Instructor, TA | Denied: Student, Guest)
IF OBJECT_ID(N'dbo.sp_EditOwnProfile', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_EditOwnProfile;
GO
CREATE PROCEDURE dbo.sp_EditOwnProfile
    @Username NVARCHAR(50),
    @Email    NVARCHAR(100),
    @FullName NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Your role (%s) cannot edit profiles.', 16, 1, @Role);
        RETURN;
    END

    UPDATE dbo.INSTRUCTOR
    SET FullName = @FullName
    WHERE Email = @Email;
END;
GO

-- 4.3 View Grades (Allowed: Admin, Instructor | Denied: TA, Student, Guest)
IF OBJECT_ID(N'dbo.sp_ViewGrades', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_ViewGrades;
GO
CREATE PROCEDURE dbo.sp_ViewGrades
    @Username  NVARCHAR(50),
    @StudentID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to view grades.', 16, 1, @Role);
        RETURN;
    END

    SELECT GradeID, StudentID, CourseID, GradeValue, DateEntered
    FROM dbo.GRADES
    WHERE (@StudentID IS NULL OR StudentID = @StudentID);
END;
GO

-- 4.4 Edit Grades (Allowed: Admin, Instructor | Denied: TA, Student, Guest)
IF OBJECT_ID(N'dbo.sp_EditGrades', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_EditGrades;
GO
CREATE PROCEDURE dbo.sp_EditGrades
    @Username   NVARCHAR(50),
    @StudentID  INT,
    @CourseID   INT,
    @GradeValue DECIMAL(5,2)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to edit grades.', 16, 1, @Role);
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.GRADES WHERE StudentID = @StudentID AND CourseID = @CourseID)
        UPDATE dbo.GRADES
        SET GradeValue = @GradeValue, DateEntered = SYSDATETIME()
        WHERE StudentID = @StudentID AND CourseID = @CourseID;
    ELSE
        INSERT INTO dbo.GRADES (StudentID, CourseID, GradeValue, DateEntered)
        VALUES (@StudentID, @CourseID, @GradeValue, SYSDATETIME());
END;
GO

-- 4.5 View Attendance (Allowed: Admin, Instructor, TA, Student [own] | Denied: Guest)
IF OBJECT_ID(N'dbo.sp_ViewAttendance', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_ViewAttendance;
GO
CREATE PROCEDURE dbo.sp_ViewAttendance
    @Username  NVARCHAR(50),
    @StudentID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) cannot view attendance.', 16, 1, @Role);
        RETURN;
    END

    IF @Role = N'Student' AND @StudentID IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Students may only view their own attendance.', 16, 1);
        RETURN;
    END

    SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded
    FROM dbo.ATTENDANCE
    WHERE (@StudentID IS NULL OR StudentID = @StudentID);
END;
GO

-- 4.6 Edit Attendance (Allowed: Admin, Instructor, TA | Denied: Student, Guest)
IF OBJECT_ID(N'dbo.sp_EditAttendance', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_EditAttendance;
GO
CREATE PROCEDURE dbo.sp_EditAttendance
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

    INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status, DateRecorded)
    VALUES (@StudentID, @CourseID, @Status, SYSDATETIME());
END;
GO

-- 4.7 Manage Users (Allowed: Admin ONLY)
IF OBJECT_ID(N'dbo.sp_ManageUsers', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_ManageUsers;
GO
CREATE PROCEDURE dbo.sp_ManageUsers
    @AdminUsername  NVARCHAR(50),
    @TargetUsername NVARCHAR(50),
    @NewRole        NVARCHAR(20),
    @NewClearance   INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@AdminUsername);

    IF @Role <> N'Admin' OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Admin can manage users.', 16, 1);
        RETURN;
    END

    UPDATE dbo.USERS
    SET [Role] = @NewRole,
        ClearanceLevel = @NewClearance
    WHERE Username = @TargetUsername;
END;
GO

-- 4.8 View Public Course Info (Allowed: All roles including Guest)
IF OBJECT_ID(N'dbo.sp_ViewPublicCourseInfo', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_ViewPublicCourseInfo;
GO
CREATE PROCEDURE dbo.sp_ViewPublicCourseInfo
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);

    IF @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Unknown user.', 16, 1);
        RETURN;
    END

    SELECT CourseID, CourseName, PublicInfo
    FROM dbo.COURSE;
END;
GO

/* Grant EXECUTE on stored procedures to appropriate roles */
GRANT EXECUTE ON dbo.sp_ViewOwnProfile       TO [Admin], [Instructor], [TA], [Student];
GRANT EXECUTE ON dbo.sp_EditOwnProfile       TO [Admin], [Instructor], [TA];
GRANT EXECUTE ON dbo.sp_ViewGrades           TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_EditGrades           TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_ViewAttendance       TO [Admin], [Instructor], [TA], [Student];
GRANT EXECUTE ON dbo.sp_EditAttendance       TO [Admin], [Instructor], [TA];
GRANT EXECUTE ON dbo.sp_ManageUsers          TO [Admin];
GRANT EXECUTE ON dbo.sp_ViewPublicCourseInfo TO [Admin], [Instructor], [TA], [Student], [Guest];
GO
