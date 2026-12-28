/* SRMS - Demo seed data (idempotent). Run AFTER 01..07. Creates the extra students, the
   login->student mapping (student1) and TA course assignment (ta1) the GUI needs, then encrypts new rows. */
USE SecureStudentDB;
GO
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
EXEC dbo.sp_Encryption_Migrate;
GO
