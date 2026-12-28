
IF DB_ID(N'SecureStudentDB') IS NULL
BEGIN
    CREATE DATABASE SecureStudentDB;
END
GO

USE SecureStudentDB;
GO

/* 1. STUDENT */
IF OBJECT_ID(N'dbo.STUDENT', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.STUDENT
    (
        StudentID INT IDENTITY(1,1) NOT NULL,
        StudentID_Encrypted VARBINARY(256) NULL,
        FullName NVARCHAR(100) NOT NULL,
        Email NVARCHAR(100) NOT NULL,
        Phone NVARCHAR(20) NULL,
        Phone_Encrypted VARBINARY(256) NULL,
        DOB DATE NULL,
        Department NVARCHAR(50) NOT NULL,
        ClearanceLevel INT NOT NULL
            CONSTRAINT DF_STUDENT_ClearanceLevel DEFAULT (1),

        CONSTRAINT PK_STUDENT PRIMARY KEY (StudentID),
        CONSTRAINT UQ_STUDENT_Email UNIQUE (Email),
        CONSTRAINT CK_STUDENT_ClearanceLevel
            CHECK (ClearanceLevel BETWEEN 0 AND 3)
    );
END
GO

/* 2. INSTRUCTOR */
IF OBJECT_ID(N'dbo.INSTRUCTOR', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.INSTRUCTOR
    (
        InstructorID INT IDENTITY(1,1) NOT NULL,
        FullName NVARCHAR(100) NOT NULL,
        Email NVARCHAR(100) NOT NULL,
        ClearanceLevel INT NOT NULL
            CONSTRAINT DF_INSTRUCTOR_ClearanceLevel DEFAULT (2),

        CONSTRAINT PK_INSTRUCTOR PRIMARY KEY (InstructorID),
        CONSTRAINT UQ_INSTRUCTOR_Email UNIQUE (Email),
        CONSTRAINT CK_INSTRUCTOR_ClearanceLevel
            CHECK (ClearanceLevel BETWEEN 0 AND 3)
    );
END
GO

/* 3. COURSE */
IF OBJECT_ID(N'dbo.COURSE', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.COURSE
    (
        CourseID INT IDENTITY(1,1) NOT NULL,
        CourseName NVARCHAR(100) NOT NULL,
        Description NVARCHAR(MAX) NULL,
        PublicInfo NVARCHAR(MAX) NULL,

        CONSTRAINT PK_COURSE PRIMARY KEY (CourseID)
    );
END
GO

/* 4. GRADES */
IF OBJECT_ID(N'dbo.GRADES', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.GRADES
    (
        GradeID INT IDENTITY(1,1) NOT NULL,
        StudentID INT NOT NULL,
        CourseID INT NOT NULL,
        GradeValue DECIMAL(5,2) NULL,
        GradeValue_Encrypted VARBINARY(256) NULL,
        DateEntered DATETIME2(0) NOT NULL
            CONSTRAINT DF_GRADES_DateEntered DEFAULT (SYSDATETIME()),

        CONSTRAINT PK_GRADES PRIMARY KEY (GradeID),
        CONSTRAINT FK_GRADES_STUDENT
            FOREIGN KEY (StudentID) REFERENCES dbo.STUDENT(StudentID),
        CONSTRAINT FK_GRADES_COURSE
            FOREIGN KEY (CourseID) REFERENCES dbo.COURSE(CourseID),
        CONSTRAINT CK_GRADES_GradeValue
            CHECK (GradeValue IS NULL OR GradeValue BETWEEN 0 AND 100),
        CONSTRAINT UQ_GRADES_Student_Course UNIQUE (StudentID, CourseID)
    );
END
GO

/* 5. ATTENDANCE */
IF OBJECT_ID(N'dbo.ATTENDANCE', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ATTENDANCE
    (
        AttendanceID INT IDENTITY(1,1) NOT NULL,
        StudentID INT NOT NULL,
        CourseID INT NOT NULL,
        Status BIT NOT NULL,
        DateRecorded DATETIME2(0) NOT NULL
            CONSTRAINT DF_ATTENDANCE_DateRecorded DEFAULT (SYSDATETIME()),

        CONSTRAINT PK_ATTENDANCE PRIMARY KEY (AttendanceID),
        CONSTRAINT FK_ATTENDANCE_STUDENT
            FOREIGN KEY (StudentID) REFERENCES dbo.STUDENT(StudentID),
        CONSTRAINT FK_ATTENDANCE_COURSE
            FOREIGN KEY (CourseID) REFERENCES dbo.COURSE(CourseID)
    );
END
GO

/* 6. USERS */
IF OBJECT_ID(N'dbo.USERS', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.USERS
    (
        Username NVARCHAR(50) NOT NULL,
        Username_Encrypted VARBINARY(256) NULL,
        [Password] VARBINARY(64) NOT NULL, -- Store a password hash, not plaintext
        [Role] NVARCHAR(20) NOT NULL,
        ClearanceLevel INT NOT NULL,

        CONSTRAINT PK_USERS PRIMARY KEY (Username),
        CONSTRAINT CK_USERS_Role
            CHECK ([Role] IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')),
        CONSTRAINT CK_USERS_ClearanceLevel
            CHECK (ClearanceLevel BETWEEN 0 AND 3)
    );
END
GO

/* Helpful indexes for common joins/searches */
IF NOT EXISTS
(
    SELECT 1 FROM sys.indexes
    WHERE name = N'IX_GRADES_StudentID' AND object_id = OBJECT_ID(N'dbo.GRADES')
)
    CREATE INDEX IX_GRADES_StudentID ON dbo.GRADES(StudentID);
GO

IF NOT EXISTS
(
    SELECT 1 FROM sys.indexes
    WHERE name = N'IX_ATTENDANCE_Student_Course'
      AND object_id = OBJECT_ID(N'dbo.ATTENDANCE')
)
    CREATE INDEX IX_ATTENDANCE_Student_Course
        ON dbo.ATTENDANCE(StudentID, CourseID);
GO

/* SAMPLE DATA
   These inserts are for development/testing only.
   Password values are SHA2-256 hashes of sample passwords.
*/
IF NOT EXISTS (SELECT 1 FROM dbo.STUDENT)
BEGIN
    INSERT INTO dbo.STUDENT
        (FullName, Email, Phone, DOB, Department, ClearanceLevel)
    VALUES
        (N'Ahmed Ali', N'ahmed.student@example.com', N'01058364071',
         '2005-03-12', N'Computer Science', 1),
        (N'Mona Hassan', N'mona.student@example.com', N'019638547442',
         '2004-08-25', N'Data Science', 1),
        (N'Omar Samir', N'omar.student@example.com', N'01589325393',
         '2005-01-17', N'Information Systems', 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.INSTRUCTOR)
BEGIN
    INSERT INTO dbo.INSTRUCTOR (FullName, Email, ClearanceLevel)
    VALUES
        (N'Dr. Hany Ibrahim', N'hany.instructor@example.com', 2),
        (N'Dr. Salma Adel', N'salma.instructor@example.com', 2);
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.COURSE)
BEGIN
    INSERT INTO dbo.COURSE (CourseName, Description, PublicInfo)
    VALUES
        (N'Database Security', N'Database security concepts and implementation.',
         N'Course overview, topics, and general announcements.'),
        (N'Data Analysis Algorithms', N'Algorithms for data analysis.',
         N'Course overview and learning objectives.'),
        (N'Advanced Databases', N'Advanced database programming and concepts.',
         N'General course information for all visitors.');
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.GRADES)
BEGIN
    INSERT INTO dbo.GRADES (StudentID, CourseID, GradeValue, DateEntered)
    VALUES
        (1, 1, 88.50, SYSDATETIME()),
        (2, 1, 92.00, SYSDATETIME()),
        (3, 2, 79.50, SYSDATETIME());
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.ATTENDANCE)
BEGIN
    INSERT INTO dbo.ATTENDANCE (StudentID, CourseID, Status, DateRecorded)
    VALUES
        (1, 1, 1, SYSDATETIME()),
        (2, 1, 1, SYSDATETIME()),
        (3, 2, 0, SYSDATETIME());
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.USERS)
BEGIN
    INSERT INTO dbo.USERS (Username, [Password], [Role], ClearanceLevel)
    VALUES
        (N'admin', HASHBYTES('SHA2_256', N'ChangeThisAdminPassword!'), N'Admin', 3),
        (N'instructor1', HASHBYTES('SHA2_256', N'ChangeThisInstructorPassword!'), N'Instructor', 2),
        (N'ta1', HASHBYTES('SHA2_256', N'ChangeThisTAPassword!'), N'TA', 1),
        (N'student1', HASHBYTES('SHA2_256', N'ChangeThisStudentPassword!'), N'Student', 1),
        (N'guest1', HASHBYTES('SHA2_256', N'ChangeThisGuestPassword!'), N'Guest', 0);
END
GO

/* QUICK VERIFICATION QUERIES */
SELECT * FROM dbo.STUDENT;
SELECT * FROM dbo.INSTRUCTOR;
SELECT * FROM dbo.COURSE;
SELECT * FROM dbo.GRADES;
SELECT * FROM dbo.ATTENDANCE;
SELECT Username, [Role], ClearanceLevel FROM dbo.USERS;
GO
