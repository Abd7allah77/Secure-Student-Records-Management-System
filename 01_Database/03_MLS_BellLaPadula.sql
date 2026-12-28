/* ============================================================================
   SRMS - Part A: Multilevel Security (MLS) - Bell-LaPadula Model
   Database: SecureStudentDB
   Clearance Mapping:
     0 = Unclassified / Public  (COURSE)
     1 = Confidential           (STUDENT, INSTRUCTOR)
     2 = Secret                 (GRADES, ATTENDANCE)
     3 = Top Secret             (USERS / Admin)
   Rules:
     1. No Read Up (NRU):  User Clearance >= Object Classification
     2. No Write Down (NWD): User Clearance <= Object Classification (Bonus +1)
   ============================================================================ */

USE SecureStudentDB;
GO

/* ----------------------------------------------------------------------------
   1. HELPER FUNCTION: Get User Clearance Level
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.fn_GetUserClearance', N'FN') IS NOT NULL
    DROP FUNCTION dbo.fn_GetUserClearance;
GO

CREATE FUNCTION dbo.fn_GetUserClearance (@Username NVARCHAR(50))
RETURNS INT
AS
BEGIN
    DECLARE @Clearance INT;
    SELECT @Clearance = ClearanceLevel
    FROM dbo.USERS
    WHERE Username = @Username;
    RETURN @Clearance;
END;
GO

/* ----------------------------------------------------------------------------
   2. CLASSIFICATION-BASED VIEWS
   ---------------------------------------------------------------------------- */

-- Unclassified (Level 0)
IF OBJECT_ID(N'dbo.vw_MLS_Course', N'V') IS NOT NULL
    DROP VIEW dbo.vw_MLS_Course;
GO
CREATE VIEW dbo.vw_MLS_Course
AS
SELECT CourseID, CourseName, Description, PublicInfo, 0 AS ClassificationLevel
FROM dbo.COURSE;
GO

-- Confidential (Level 1)
IF OBJECT_ID(N'dbo.vw_MLS_Student', N'V') IS NOT NULL
    DROP VIEW dbo.vw_MLS_Student;
GO
CREATE VIEW dbo.vw_MLS_Student
AS
SELECT StudentID, FullName, Email, Phone, DOB, Department, ClearanceLevel AS ClassificationLevel
FROM dbo.STUDENT;
GO

IF OBJECT_ID(N'dbo.vw_MLS_Instructor', N'V') IS NOT NULL
    DROP VIEW dbo.vw_MLS_Instructor;
GO
CREATE VIEW dbo.vw_MLS_Instructor
AS
SELECT InstructorID, FullName, Email, ClearanceLevel AS ClassificationLevel
FROM dbo.INSTRUCTOR;
GO

-- Secret (Level 2)
IF OBJECT_ID(N'dbo.vw_MLS_Grades', N'V') IS NOT NULL
    DROP VIEW dbo.vw_MLS_Grades;
GO
CREATE VIEW dbo.vw_MLS_Grades
AS
SELECT GradeID, StudentID, CourseID, GradeValue, DateEntered, 2 AS ClassificationLevel
FROM dbo.GRADES;
GO

IF OBJECT_ID(N'dbo.vw_MLS_Attendance', N'V') IS NOT NULL
    DROP VIEW dbo.vw_MLS_Attendance;
GO
CREATE VIEW dbo.vw_MLS_Attendance
AS
SELECT AttendanceID, StudentID, CourseID, Status, DateRecorded, 2 AS ClassificationLevel
FROM dbo.ATTENDANCE;
GO

/* ----------------------------------------------------------------------------
   3. NO READ UP (NRU) ENFORCEMENT PROCEDURE
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sp_MLS_ReadTable', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_MLS_ReadTable;
GO

CREATE PROCEDURE dbo.sp_MLS_ReadTable
    @Username  NVARCHAR(50),
    @TableName NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @UserClearance INT = dbo.fn_GetUserClearance(@Username);
    DECLARE @RequiredLevel INT;

    IF @UserClearance IS NULL
    BEGIN
        RAISERROR(N'MLS ERROR: Unknown user.', 16, 1);
        RETURN;
    END

    SET @RequiredLevel = CASE UPPER(@TableName)
        WHEN N'COURSE'     THEN 0
        WHEN N'STUDENT'    THEN 1
        WHEN N'INSTRUCTOR' THEN 1
        WHEN N'GRADES'     THEN 2
        WHEN N'ATTENDANCE' THEN 2
        WHEN N'USERS'      THEN 3
        ELSE -1
    END;

    IF @RequiredLevel = -1
    BEGIN
        RAISERROR(N'MLS ERROR: Unknown table %s.', 16, 1, @TableName);
        RETURN;
    END

    -- Bell-LaPadula: No Read Up (Simple Security Property)
    IF @UserClearance < @RequiredLevel
    BEGIN
        RAISERROR(N'MLS BLOCKED (No Read Up): User clearance (%d) cannot read %s (Level %d).',
                  16, 1, @UserClearance, @TableName, @RequiredLevel);
        RETURN;
    END

    IF UPPER(@TableName) = N'COURSE'
        SELECT * FROM dbo.vw_MLS_Course;
    ELSE IF UPPER(@TableName) = N'STUDENT'
        SELECT * FROM dbo.vw_MLS_Student WHERE ClassificationLevel <= @UserClearance;
    ELSE IF UPPER(@TableName) = N'INSTRUCTOR'
        SELECT * FROM dbo.vw_MLS_Instructor WHERE ClassificationLevel <= @UserClearance;
    ELSE IF UPPER(@TableName) = N'GRADES'
        SELECT * FROM dbo.vw_MLS_Grades;
    ELSE IF UPPER(@TableName) = N'ATTENDANCE'
        SELECT * FROM dbo.vw_MLS_Attendance;
    ELSE IF UPPER(@TableName) = N'USERS'
        SELECT Username, [Role], ClearanceLevel FROM dbo.USERS;
END;
GO

/* ----------------------------------------------------------------------------
   4. NO WRITE DOWN (NWD) ENFORCEMENT PROCEDURE (Bonus +1)
      "A user with a higher security clearance is NOT allowed to write data into
       a location (table, column, file) that has a LOWER security classification."
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sp_MLS_WriteCourseInfo', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_MLS_WriteCourseInfo;
GO

CREATE PROCEDURE dbo.sp_MLS_WriteCourseInfo
    @Username   NVARCHAR(50),
    @CourseName NVARCHAR(100),
    @PublicInfo NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @UserClearance INT = dbo.fn_GetUserClearance(@Username);
    DECLARE @TargetLevel   INT = 0; -- COURSE is Unclassified (0)

    IF @UserClearance IS NULL
    BEGIN
        RAISERROR(N'MLS ERROR: Unknown user.', 16, 1);
        RETURN;
    END

    -- Bell-LaPadula: No Write Down (*-Property)
    IF @UserClearance > @TargetLevel
    BEGIN
        RAISERROR(N'MLS BLOCKED (No Write Down): User clearance (%d) cannot write to Unclassified COURSE (Level %d).',
                  16, 1, @UserClearance, @TargetLevel);
        RETURN;
    END

    INSERT INTO dbo.COURSE (CourseName, PublicInfo)
    VALUES (@CourseName, @PublicInfo);
END;
GO
