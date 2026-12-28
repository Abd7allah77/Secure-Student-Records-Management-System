/* ============================================================================
   SRMS - Test cases: Encryption (At Rest) + Inference Control
   Run after SRMS_Encryption_InferenceControl.sql. Screenshot each result for the report.
   ============================================================================ */
USE SecureStudentDB;
GO

/* ---- OPTIONAL DEMO DATA (so groups of >= 3 exist). Safe to skip/re-run. ---- */
IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT WHERE Email = N'sara.student@example.com')
BEGIN
    INSERT INTO dbo.STUDENT (FullName, Email, Phone, DOB, Department, ClearanceLevel)
    VALUES (N'Sara Khaled',   N'sara.student@example.com',    N'01011112222', '2005-05-02', N'Computer Science', 1),
           (N'Youssef Nabil', N'youssef.student@example.com', N'01233334444', '2004-11-30', N'Computer Science', 1);
    DECLARE @s4 INT = (SELECT StudentID FROM dbo.STUDENT WHERE Email = N'sara.student@example.com');
    DECLARE @s5 INT = (SELECT StudentID FROM dbo.STUDENT WHERE Email = N'youssef.student@example.com');
    INSERT INTO dbo.GRADES (StudentID, CourseID, GradeValue) VALUES (@s4, 1, 85.00), (@s5, 1, 67.50);
    INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status) VALUES (@s4, 1, 1), (@s5, 1, 0);
END
IF NOT EXISTS (SELECT 1 FROM dbo.USER_STUDENT_MAP WHERE Username = N'student1')
    INSERT INTO dbo.USER_STUDENT_MAP (Username, StudentID)
    SELECT N'student1', StudentID FROM dbo.STUDENT WHERE Email = N'ahmed.student@example.com';
INSERT INTO dbo.TA_COURSES (Username, CourseID)
SELECT N'ta1', c.CourseID FROM dbo.COURSE c
WHERE c.CourseID IN (1, 2)
  AND NOT EXISTS (SELECT 1 FROM dbo.TA_COURSES t WHERE t.Username = N'ta1' AND t.CourseID = c.CourseID);
EXEC dbo.sp_Encryption_Migrate;   -- encrypts the rows just added
GO

PRINT '=== 1. ENCRYPTION TESTS ===';

-- 1.1 Ciphertext exists in the raw tables (unreadable VARBINARY)
SELECT StudentID, Phone_Encrypted, StudentID_Encrypted FROM dbo.STUDENT;
SELECT GradeID, GradeValue_Encrypted FROM dbo.GRADES;
SELECT Username, Username_Encrypted FROM dbo.USERS;

-- 1.2 Instructor reads decrypted grades (SHOULD SUCCEED)
EXEC dbo.sp_Secure_ViewGrades @Username = N'instructor1';

-- 1.3 Instructor writes a grade -> stored encrypted, plaintext column NULL
EXEC dbo.sp_Secure_EditGrades @Username = N'instructor1', @StudentID = 3, @CourseID = 2, @GradeValue = 81.25;
EXEC dbo.sp_Secure_ViewGrades @Username = N'instructor1', @StudentID = 3;
SELECT GradeValue, GradeValue_Encrypted FROM dbo.GRADES WHERE StudentID = 3 AND CourseID = 2;

-- 1.4 TA / Student cannot read grades (SHOULD FAIL - RBAC)
BEGIN TRY
    EXEC dbo.sp_Secure_ViewGrades @Username = N'ta1';
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (TA View Grades): ' + ERROR_MESSAGE();
END CATCH

-- 1.5 Student sees own profile with decrypted phone
EXEC dbo.sp_Secure_ViewOwnProfile @Username = N'student1';

-- 1.6 Login: Person 1's SHA2-256 users still work; wrong password -> 0 rows
EXEC dbo.sp_Login @Username = N'student1', @PlainPassword = N'ChangeThisStudentPassword!';
EXEC dbo.sp_Login @Username = N'student1', @PlainPassword = N'wrong-password';

-- 1.7 New user via Admin: salted SHA2-512
EXEC dbo.sp_RegisterUser @AdminUsername = N'admin', @NewUsername = N'student_test',
     @PlainPassword = N'Test@12345', @NewRole = N'Student', @NewClearance = 1;
EXEC dbo.sp_Login @Username = N'student_test', @PlainPassword = N'Test@12345';
SELECT u.Username, LEN(u.[Password]) AS HashBytes, s.Salt
FROM dbo.USERS u LEFT JOIN dbo.USER_SALTS s ON s.Username = u.Username;

-- 1.8 Non-admin cannot create users (SHOULD FAIL)
BEGIN TRY
    EXEC dbo.sp_RegisterUser @AdminUsername = N'student1', @NewUsername = N'x',
         @PlainPassword = N'x', @NewRole = N'Admin', @NewClearance = 3;
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (Student RegisterUser): ' + ERROR_MESSAGE();
END CATCH
GO

PRINT '=== 2. INFERENCE CONTROL TESTS ===';

-- 2.1 Course 1: 4 graded students (SHOULD SUCCEED)
EXEC dbo.sp_Stats_AvgGradeByCourse @Username = N'instructor1', @CourseID = 1;

-- 2.2 Course 2: 1 graded student (SHOULD FAIL - would reveal that grade)
BEGIN TRY
    EXEC dbo.sp_Stats_AvgGradeByCourse @Username = N'instructor1', @CourseID = 2;
END TRY
BEGIN CATCH
    PRINT 'Expected Inference Block (course 2): ' + ERROR_MESSAGE();
END CATCH

-- 2.3 Department: Computer Science = 3 students (SUCCEED), Information Systems = 1 (FAIL)
EXEC dbo.sp_Stats_AvgGradeByDepartment @Username = N'instructor1', @Department = N'Computer Science';
BEGIN TRY
    EXEC dbo.sp_Stats_AvgGradeByDepartment @Username = N'instructor1', @Department = N'Information Systems';
END TRY
BEGIN CATCH
    PRINT 'Expected Inference Block (department): ' + ERROR_MESSAGE();
END CATCH

-- 2.4 Attendance rate for Student/TA: group >= 3 only
EXEC dbo.sp_Stats_AttendanceRateByCourse @Username = N'student1', @CourseID = 1;
BEGIN TRY
    EXEC dbo.sp_Stats_AttendanceRateByCourse @Username = N'student1', @CourseID = 2;
END TRY
BEGIN CATCH
    PRINT 'Expected Inference Block (attendance course 2): ' + ERROR_MESSAGE();
END CATCH

-- 2.5 TA cannot see grade statistics (SHOULD FAIL - RBAC)
BEGIN TRY
    EXEC dbo.sp_Stats_AvgGradeByCourse @Username = N'ta1', @CourseID = 1;
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (TA grade stats): ' + ERROR_MESSAGE();
END CATCH

-- 2.6 Restricted views (no phone / DOB / clearance), reached through procedures
EXEC dbo.sp_TA_ViewMyStudents @Username = N'ta1';
EXEC dbo.sp_Student_ViewMyProfile @Username = N'student1';
EXEC dbo.sp_Student_ViewMyAttendance @Username = N'student1';
BEGIN TRY
    EXEC dbo.sp_TA_ViewMyStudents @Username = N'student1';   -- wrong role
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (Student -> TA view): ' + ERROR_MESSAGE();
END CATCH

-- 2.7 Audit trail
SELECT * FROM dbo.INFERENCE_LOG ORDER BY LogID;
GO
