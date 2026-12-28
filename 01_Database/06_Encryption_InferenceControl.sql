/* ============================================================================
   SRMS - Part A: Encryption (At Rest) + Inference Control      (Person: Abdelrahman)
   Database: SecureStudentDB
   *** ADDITIVE ONLY: this script does NOT alter or drop any object written by
       the other team members (tables, views, procedures stay exactly as they are).
       It only creates NEW objects (prefixed sp_Secure_ / vw_ / new tables) and fills
       the *_Encrypted columns that Person 1 already created. ***
   RUN ORDER: Person1 setup -> SRMS_RBAC -> SRMS_MLS -> SRMS_FlowControl -> THIS FILE
   Clearance scale (Person 1): 0=Unclassified 1=Confidential 2=Secret 3=Top Secret
   ============================================================================ */

USE SecureStudentDB;
GO

/* ============================================================================
   PART 1 - ENCRYPTION AT REST
   ============================================================================ */

/* 1.1 Key hierarchy: DB master key -> certificate -> AES-256 symmetric key */
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'##MS_DatabaseMasterKey##')
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = N'Ch@nge_This_Str0ng_MasterKey_2026!';
GO
IF NOT EXISTS (SELECT 1 FROM sys.certificates WHERE name = N'SRMS_Cert')
    CREATE CERTIFICATE SRMS_Cert WITH SUBJECT = N'SRMS data protection certificate';
GO
IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name = N'SRMS_AES_Key')
    CREATE SYMMETRIC KEY SRMS_AES_Key
        WITH ALGORITHM = AES_256
        ENCRYPTION BY CERTIFICATE SRMS_Cert;
GO

/* !! RESTORING A .bak ON ANOTHER MACHINE !!  decryption fails until you run once:
       USE SecureStudentDB;
       OPEN MASTER KEY DECRYPTION BY PASSWORD = N'Ch@nge_This_Str0ng_MasterKey_2026!';
       ALTER MASTER KEY ADD ENCRYPTION BY SERVICE MASTER KEY;                          */

/* 1.2 New helper tables (new objects only - existing tables are not changed) */
IF OBJECT_ID(N'dbo.USER_SALTS', N'U') IS NULL
    CREATE TABLE dbo.USER_SALTS          -- salt for users created through sp_RegisterUser
    (
        Username NVARCHAR(50) NOT NULL PRIMARY KEY,
        Salt     VARBINARY(16) NOT NULL,
        CONSTRAINT FK_USER_SALTS_USERS FOREIGN KEY (Username) REFERENCES dbo.USERS(Username)
    );
GO
IF OBJECT_ID(N'dbo.USER_STUDENT_MAP', N'U') IS NULL
    CREATE TABLE dbo.USER_STUDENT_MAP    -- which STUDENT row belongs to which Student login
    (
        Username  NVARCHAR(50) NOT NULL PRIMARY KEY,
        StudentID INT NOT NULL,
        CONSTRAINT FK_USM_USERS   FOREIGN KEY (Username)  REFERENCES dbo.USERS(Username),
        CONSTRAINT FK_USM_STUDENT FOREIGN KEY (StudentID) REFERENCES dbo.STUDENT(StudentID)
    );
GO
IF OBJECT_ID(N'dbo.TA_COURSES', N'U') IS NULL
    CREATE TABLE dbo.TA_COURSES          -- courses assigned to each TA
    (
        Username NVARCHAR(50) NOT NULL,
        CourseID INT NOT NULL,
        CONSTRAINT PK_TA_COURSES PRIMARY KEY (Username, CourseID),
        CONSTRAINT FK_TA_COURSES_USERS  FOREIGN KEY (Username) REFERENCES dbo.USERS(Username),
        CONSTRAINT FK_TA_COURSES_COURSE FOREIGN KEY (CourseID) REFERENCES dbo.COURSE(CourseID)
    );
GO
IF OBJECT_ID(N'dbo.INFERENCE_LOG', N'U') IS NULL
    CREATE TABLE dbo.INFERENCE_LOG
    (
        LogID     INT IDENTITY(1,1) PRIMARY KEY,
        Username  NVARCHAR(50)  NOT NULL,
        QueryName NVARCHAR(100) NOT NULL,
        GroupSize INT           NOT NULL,
        Outcome   NVARCHAR(20)  NOT NULL,   -- BLOCKED / ALLOWED
        EventTime DATETIME2(0)  NOT NULL DEFAULT (SYSDATETIME())
    );
GO

/* 1.3 Fill Person 1's *_Encrypted columns with AES (EncryptByKey). Safe to re-run any time.
       Plaintext columns (Phone, GradeValue) are NOT touched here - see optional cleanup at the bottom. */
CREATE OR ALTER PROCEDURE dbo.sp_Encryption_Migrate
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        UPDATE dbo.STUDENT
        SET StudentID_Encrypted = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), StudentID))
        WHERE StudentID_Encrypted IS NULL;

        UPDATE dbo.STUDENT
        SET Phone_Encrypted = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), Phone)
        WHERE Phone IS NOT NULL AND Phone_Encrypted IS NULL;

        UPDATE dbo.GRADES
        SET GradeValue_Encrypted = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), GradeValue))
        WHERE GradeValue IS NOT NULL AND GradeValue_Encrypted IS NULL;

        UPDATE dbo.USERS
        SET Username_Encrypted = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), Username)
        WHERE Username_Encrypted IS NULL;

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO
EXEC dbo.sp_Encryption_Migrate;
GO

/* 1.4 Passwords.
       Existing users keep Person 1's SHA2-256 hash untouched (sp_Login still accepts it).
       New users created with sp_RegisterUser get salted SHA2-512 (64 bytes, fits VARBINARY(64)). */
CREATE OR ALTER PROCEDURE dbo.sp_RegisterUser
    @AdminUsername NVARCHAR(50),
    @NewUsername   NVARCHAR(50),
    @PlainPassword NVARCHAR(100),
    @NewRole       NVARCHAR(20),
    @NewClearance  INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@AdminUsername);
    IF @Role IS NULL OR @Role <> N'Admin'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Admin can create users.', 16, 1);
        RETURN;
    END

    DECLARE @Salt VARBINARY(16) = CRYPT_GEN_RANDOM(16);
    BEGIN TRY
        BEGIN TRAN;
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        INSERT INTO dbo.USERS (Username, Username_Encrypted, [Password], [Role], ClearanceLevel)
        VALUES (@NewUsername,
                EncryptByKey(Key_GUID(N'SRMS_AES_Key'), @NewUsername),
                HASHBYTES('SHA2_512', @Salt + CONVERT(VARBINARY(MAX), @PlainPassword)),
                @NewRole, @NewClearance);
        INSERT INTO dbo.USER_SALTS (Username, Salt) VALUES (@NewUsername, @Salt);
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Login
    @Username      NVARCHAR(50),
    @PlainPassword NVARCHAR(100)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Stored VARBINARY(64), @Role NVARCHAR(20), @Clr INT,
            @Salt VARBINARY(16), @Ok BIT = 0;

    SELECT @Stored = [Password], @Role = [Role], @Clr = ClearanceLevel
    FROM dbo.USERS WHERE Username = @Username;
    SELECT @Salt = Salt FROM dbo.USER_SALTS WHERE Username = @Username;

    IF @Stored IS NOT NULL
    BEGIN
        IF @Salt IS NOT NULL
        BEGIN
            IF @Stored = HASHBYTES('SHA2_512', @Salt + CONVERT(VARBINARY(MAX), @PlainPassword)) SET @Ok = 1;
        END
        ELSE IF @Stored = HASHBYTES('SHA2_256', @PlainPassword) SET @Ok = 1;   -- Person 1 format
    END

    -- Empty result set = failed login (same answer for unknown user and wrong password)
    IF @Ok = 1
        SELECT @Username AS Username, @Role AS [Role], @Clr AS ClearanceLevel,
               (SELECT StudentID FROM dbo.USER_STUDENT_MAP WHERE Username = @Username) AS StudentID;
END;
GO

/* 1.5 Encrypted-aware procedures (NEW names; Person 2/RBAC's procedures are untouched).
       Same style: @Username -> fn_GetUserRole / fn_GetUserClearance.
       Value = decrypted ciphertext, or plaintext if a legacy row has not been migrated yet. */
CREATE OR ALTER PROCEDURE dbo.sp_Secure_ViewGrades
    @Username  NVARCHAR(50),
    @StudentID INT = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @Clr  INT = dbo.fn_GetUserClearance(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to view grades.', 16, 1, @Role);
        RETURN;
    END
    IF @Clr < 2   -- GRADES = Secret (2): No Read Up
    BEGIN
        RAISERROR(N'MLS BLOCKED (No Read Up): User clearance (%d) cannot read GRADES (Level 2).', 16, 1, @Clr);
        RETURN;
    END

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        SELECT GradeID, StudentID, CourseID,
               COALESCE(CONVERT(DECIMAL(5,2), CONVERT(NVARCHAR(20), DecryptByKey(GradeValue_Encrypted))), GradeValue) AS GradeValue,
               DateEntered
        FROM dbo.GRADES
        WHERE (@StudentID IS NULL OR StudentID = @StudentID);
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Secure_EditGrades
    @Username   NVARCHAR(50),
    @StudentID  INT,
    @CourseID   INT,
    @GradeValue DECIMAL(5,2)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @Clr  INT = dbo.fn_GetUserClearance(@Username);

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to edit grades.', 16, 1, @Role);
        RETURN;
    END
    IF @Clr < 2
    BEGIN
        RAISERROR(N'MLS BLOCKED (No Read Up): User clearance (%d) cannot access GRADES (Level 2).', 16, 1, @Clr);
        RETURN;
    END

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;

        IF EXISTS (SELECT 1 FROM dbo.GRADES WHERE StudentID = @StudentID AND CourseID = @CourseID)
            UPDATE dbo.GRADES
            SET GradeValue = NULL,      -- plaintext is never written here
                GradeValue_Encrypted = EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), @GradeValue)),
                DateEntered = SYSDATETIME()
            WHERE StudentID = @StudentID AND CourseID = @CourseID;
        ELSE
            INSERT INTO dbo.GRADES (StudentID, CourseID, GradeValue, GradeValue_Encrypted, DateEntered)
            VALUES (@StudentID, @CourseID, NULL,
                    EncryptByKey(Key_GUID(N'SRMS_AES_Key'), CONVERT(NVARCHAR(20), @GradeValue)),
                    SYSDATETIME());

        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Secure_ViewOwnProfile     -- Student: own row, phone decrypted
    @Username NVARCHAR(50)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    IF @Role IS NULL OR @Role <> N'Student'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Students can use this procedure.', 16, 1);
        RETURN;
    END

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        SELECT s.StudentID, s.FullName, s.Email,
               COALESCE(CONVERT(NVARCHAR(20), DecryptByKey(s.Phone_Encrypted)), s.Phone) AS Phone,
               s.DOB, s.Department
        FROM dbo.STUDENT s
        JOIN dbo.USER_STUDENT_MAP m ON m.StudentID = s.StudentID
        WHERE m.Username = @Username;
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   PART 2 - INFERENCE CONTROL
   ============================================================================ */

/* 2.1 Restricted views (no Phone / DOB / ClearanceLevel). Each carries the owner's Username
       so the procedures below can filter rows; roles get NO direct SELECT on them (see 2.4). */
CREATE OR ALTER VIEW dbo.vw_TA_StudentInfo
AS
SELECT t.Username AS TAUsername, t.CourseID, c.CourseName,
       s.StudentID, s.FullName, s.Email, s.Department
FROM dbo.TA_COURSES t
JOIN dbo.COURSE c ON c.CourseID = t.CourseID
JOIN (SELECT StudentID, CourseID FROM dbo.ATTENDANCE
      UNION
      SELECT StudentID, CourseID FROM dbo.GRADES) reg ON reg.CourseID = t.CourseID  -- "registered" = has records in the course
JOIN dbo.STUDENT s ON s.StudentID = reg.StudentID;
GO

CREATE OR ALTER VIEW dbo.vw_Student_OwnProfile
AS
SELECT m.Username, s.StudentID, s.FullName, s.Email, s.DOB, s.Department
FROM dbo.STUDENT s
JOIN dbo.USER_STUDENT_MAP m ON m.StudentID = s.StudentID;
GO

CREATE OR ALTER VIEW dbo.vw_Student_OwnAttendance
AS
SELECT m.Username, a.StudentID, a.CourseID, a.Status, a.DateRecorded
FROM dbo.ATTENDANCE a
JOIN dbo.USER_STUDENT_MAP m ON m.StudentID = a.StudentID;
GO

/* 2.2 Procedures serving the restricted views */
CREATE OR ALTER PROCEDURE dbo.sp_TA_ViewMyStudents
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    IF @Role IS NULL OR @Role <> N'TA'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only TAs can use this view.', 16, 1);
        RETURN;
    END

    SELECT CourseID, CourseName, StudentID, FullName, Email, Department
    FROM dbo.vw_TA_StudentInfo
    WHERE TAUsername = @Username;     -- only the TA's assigned courses
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Student_ViewMyProfile
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    IF @Role IS NULL OR @Role <> N'Student'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Students can use this view.', 16, 1);
        RETURN;
    END

    SELECT StudentID, FullName, Email, DOB, Department
    FROM dbo.vw_Student_OwnProfile WHERE Username = @Username;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Student_ViewMyAttendance
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    IF @Role IS NULL OR @Role <> N'Student'
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Only Students can use this view.', 16, 1);
        RETURN;
    END

    SELECT CourseID, Status, DateRecorded
    FROM dbo.vw_Student_OwnAttendance WHERE Username = @Username;
END;
GO

/* 2.3 Query Set Size Control (minimum group size = 3):
       an aggregate over fewer than 3 students would reveal an individual, so it is blocked and logged. */
CREATE OR ALTER PROCEDURE dbo.sp_Stats_AvgGradeByCourse
    @Username NVARCHAR(50),
    @CourseID INT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @MinSize INT = 3, @N INT;

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to view grade statistics.', 16, 1, @Role);
        RETURN;
    END

    SELECT @N = COUNT(DISTINCT StudentID) FROM dbo.GRADES
    WHERE CourseID = @CourseID AND (GradeValue_Encrypted IS NOT NULL OR GradeValue IS NOT NULL);

    IF @N < @MinSize
    BEGIN
        INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
        VALUES (@Username, N'AvgGradeByCourse ' + CONVERT(NVARCHAR(10), @CourseID), @N, N'BLOCKED');
        RAISERROR(N'INFERENCE CONTROL BLOCKED: query set size (%d) is below the minimum (%d).', 16, 1, @N, @MinSize);
        RETURN;
    END

    INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
    VALUES (@Username, N'AvgGradeByCourse ' + CONVERT(NVARCHAR(10), @CourseID), @N, N'ALLOWED');

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        SELECT @CourseID AS CourseID, @N AS GroupSize,
               CAST(AVG(COALESCE(CONVERT(DECIMAL(5,2), CONVERT(NVARCHAR(20), DecryptByKey(GradeValue_Encrypted))), GradeValue)) AS DECIMAL(5,2)) AS AvgGrade
        FROM dbo.GRADES
        WHERE CourseID = @CourseID AND (GradeValue_Encrypted IS NOT NULL OR GradeValue IS NOT NULL);
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Stats_AvgGradeByDepartment
    @Username   NVARCHAR(50),
    @Department NVARCHAR(50)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @MinSize INT = 3, @N INT;

    IF @Role NOT IN (N'Admin', N'Instructor') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) is not permitted to view grade statistics.', 16, 1, @Role);
        RETURN;
    END

    SELECT @N = COUNT(DISTINCT g.StudentID)
    FROM dbo.GRADES g JOIN dbo.STUDENT s ON s.StudentID = g.StudentID
    WHERE s.Department = @Department AND (g.GradeValue_Encrypted IS NOT NULL OR g.GradeValue IS NOT NULL);

    IF @N < @MinSize
    BEGIN
        INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
        VALUES (@Username, N'AvgGradeByDepartment ' + @Department, @N, N'BLOCKED');
        RAISERROR(N'INFERENCE CONTROL BLOCKED: query set size (%d) is below the minimum (%d).', 16, 1, @N, @MinSize);
        RETURN;
    END

    INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
    VALUES (@Username, N'AvgGradeByDepartment ' + @Department, @N, N'ALLOWED');

    BEGIN TRY
        OPEN SYMMETRIC KEY SRMS_AES_Key DECRYPTION BY CERTIFICATE SRMS_Cert;
        SELECT @Department AS Department, @N AS GroupSize,
               CAST(AVG(COALESCE(CONVERT(DECIMAL(5,2), CONVERT(NVARCHAR(20), DecryptByKey(g.GradeValue_Encrypted))), g.GradeValue)) AS DECIMAL(5,2)) AS AvgGrade
        FROM dbo.GRADES g JOIN dbo.STUDENT s ON s.StudentID = g.StudentID
        WHERE s.Department = @Department AND (g.GradeValue_Encrypted IS NOT NULL OR g.GradeValue IS NOT NULL);
        CLOSE SYMMETRIC KEY SRMS_AES_Key;
    END TRY
    BEGIN CATCH
        CLOSE ALL SYMMETRIC KEYS;
        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_Stats_AttendanceRateByCourse
    @Username NVARCHAR(50),
    @CourseID INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Role NVARCHAR(20) = dbo.fn_GetUserRole(@Username);
    DECLARE @MinSize INT = 3, @N INT;

    IF @Role NOT IN (N'Admin', N'Instructor', N'TA', N'Student') OR @Role IS NULL
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): Role (%s) cannot view attendance statistics.', 16, 1, @Role);
        RETURN;
    END

    IF @Role = N'TA' AND NOT EXISTS (SELECT 1 FROM dbo.TA_COURSES WHERE Username = @Username AND CourseID = @CourseID)
    BEGIN
        RAISERROR(N'ACCESS DENIED (RBAC): This course is not assigned to you.', 16, 1);
        RETURN;
    END

    SELECT @N = COUNT(DISTINCT StudentID) FROM dbo.ATTENDANCE WHERE CourseID = @CourseID;

    IF @N < @MinSize
    BEGIN
        INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
        VALUES (@Username, N'AttendanceRateByCourse ' + CONVERT(NVARCHAR(10), @CourseID), @N, N'BLOCKED');
        RAISERROR(N'INFERENCE CONTROL BLOCKED: query set size (%d) is below the minimum (%d).', 16, 1, @N, @MinSize);
        RETURN;
    END

    INSERT INTO dbo.INFERENCE_LOG (Username, QueryName, GroupSize, Outcome)
    VALUES (@Username, N'AttendanceRateByCourse ' + CONVERT(NVARCHAR(10), @CourseID), @N, N'ALLOWED');

    SELECT @CourseID AS CourseID, @N AS GroupSize,
           CAST(100.0 * SUM(CAST(Status AS INT)) / COUNT(*) AS DECIMAL(5,2)) AS AttendancePercent
    FROM dbo.ATTENDANCE WHERE CourseID = @CourseID;
END;
GO

/* 2.4 Permissions - only on the objects created by this script */
DENY SELECT ON dbo.vw_TA_StudentInfo        TO [TA], [Student], [Guest], [Instructor];
DENY SELECT ON dbo.vw_Student_OwnProfile    TO [TA], [Student], [Guest], [Instructor];
DENY SELECT ON dbo.vw_Student_OwnAttendance TO [TA], [Student], [Guest], [Instructor];

DENY SELECT, INSERT, UPDATE, DELETE ON dbo.TA_COURSES        TO [TA], [Student], [Guest], [Instructor];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.USER_STUDENT_MAP  TO [TA], [Student], [Guest], [Instructor];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.USER_SALTS        TO [TA], [Student], [Guest], [Instructor];
DENY SELECT, INSERT, UPDATE, DELETE ON dbo.INFERENCE_LOG     TO [TA], [Student], [Guest], [Instructor];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.TA_COURSES       TO [Admin];
GRANT SELECT, INSERT, UPDATE, DELETE ON dbo.USER_STUDENT_MAP TO [Admin];
GRANT SELECT ON dbo.INFERENCE_LOG                            TO [Admin];

DENY VIEW DEFINITION ON SYMMETRIC KEY::SRMS_AES_Key TO [TA], [Student], [Guest], [Instructor];
DENY VIEW DEFINITION ON CERTIFICATE::SRMS_Cert      TO [TA], [Student], [Guest], [Instructor];

GRANT EXECUTE ON dbo.sp_Login                        TO PUBLIC;
GRANT EXECUTE ON dbo.sp_RegisterUser                 TO [Admin];
GRANT EXECUTE ON dbo.sp_Secure_ViewGrades            TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_Secure_EditGrades            TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_Secure_ViewOwnProfile        TO [Student];
GRANT EXECUTE ON dbo.sp_TA_ViewMyStudents            TO [TA];
GRANT EXECUTE ON dbo.sp_Student_ViewMyProfile        TO [Student];
GRANT EXECUTE ON dbo.sp_Student_ViewMyAttendance     TO [Student];
GRANT EXECUTE ON dbo.sp_Stats_AvgGradeByCourse       TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_Stats_AvgGradeByDepartment   TO [Admin], [Instructor];
GRANT EXECUTE ON dbo.sp_Stats_AttendanceRateByCourse TO [Admin], [Instructor], [TA], [Student];
GO

/* ============================================================================
   OPTIONAL - RUN ONLY WHEN THE WHOLE TEAM AGREES (final step before delivery)
   Removes the plaintext copies so nothing sensitive is stored readable.
   After this, the OLD procedures (sp_ViewGrades, sp_EditGrades, sp_ViewOwnProfile, the MLS
   views) will show NULL for grades/phones, so the GUI must call the sp_Secure_* procedures.
   ============================================================================ */
-- UPDATE dbo.STUDENT SET Phone = NULL      WHERE Phone_Encrypted IS NOT NULL;
-- UPDATE dbo.GRADES  SET GradeValue = NULL WHERE GradeValue_Encrypted IS NOT NULL;
