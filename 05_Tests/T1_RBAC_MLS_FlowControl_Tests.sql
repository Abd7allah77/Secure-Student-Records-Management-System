/* ============================================================================
   SRMS - Security Verification Test Cases (RBAC, MLS, Flow Control)
   Database: SecureStudentDB
   Run this script after executing:
     1. SRMS_Person1_Database_Setup (2).sql
     2. SRMS_RBAC.sql
     3. SRMS_MLS.sql
     4. SRMS_FlowControl.sql
   ============================================================================ */

USE SecureStudentDB;
GO

PRINT '=== 1. RBAC TESTS ===';

-- Test 1.1: Instructor viewing grades (SHOULD SUCCEED)
EXEC dbo.sp_ViewGrades @Username = N'instructor1';

-- Test 1.2: TA attempting to view grades (SHOULD FAIL - RBAC)
BEGIN TRY
    EXEC dbo.sp_ViewGrades @Username = N'ta1';
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (TA View Grades): ' + ERROR_MESSAGE();
END CATCH

-- Test 1.3: Guest attempting to view profile (SHOULD FAIL - RBAC)
BEGIN TRY
    EXEC dbo.sp_ViewOwnProfile @Username = N'guest1', @Email = N'ahmed.student@example.com';
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (Guest View Profile): ' + ERROR_MESSAGE();
END CATCH

-- Test 1.4: Guest viewing public course info (SHOULD SUCCEED)
EXEC dbo.sp_ViewPublicCourseInfo @Username = N'guest1';

-- Test 1.5: Student attempting to manage users (SHOULD FAIL - RBAC)
BEGIN TRY
    EXEC dbo.sp_ManageUsers @AdminUsername = N'student1', @TargetUsername = N'guest1', @NewRole = N'Admin', @NewClearance = 3;
END TRY
BEGIN CATCH
    PRINT 'Expected RBAC Block (Student Manage Users): ' + ERROR_MESSAGE();
END CATCH
GO

PRINT '=== 2. MLS (BELL-LAPADULA) TESTS ===';

-- Test 2.1: No Read Up - Student (Clearance 1) reading GRADES (Level 2) (SHOULD FAIL)
BEGIN TRY
    EXEC dbo.sp_MLS_ReadTable @Username = N'student1', @TableName = N'GRADES';
END TRY
BEGIN CATCH
    PRINT 'Expected MLS NRU Block (Student Read Grades): ' + ERROR_MESSAGE();
END CATCH

-- Test 2.2: Instructor (Clearance 2) reading GRADES (Level 2) (SHOULD SUCCEED)
EXEC dbo.sp_MLS_ReadTable @Username = N'instructor1', @TableName = N'GRADES';

-- Test 2.3: No Write Down (Bonus +1) - Instructor (Clearance 2) writing to COURSE (Level 0) (SHOULD FAIL)
BEGIN TRY
    EXEC dbo.sp_MLS_WriteCourseInfo @Username = N'instructor1', @CourseName = N'Leaked Course', @PublicInfo = N'Secret data';
END TRY
BEGIN CATCH
    PRINT 'Expected MLS NWD Block (Instructor Write Course): ' + ERROR_MESSAGE();
END CATCH
GO

PRINT '=== 3. FLOW CONTROL TESTS ===';

-- Test 3.1: Down-flow from GRADES (Secret=2) to COURSE (Unclassified=0) (SHOULD FAIL)
BEGIN TRY
    EXEC dbo.sp_FlowControl_CheckTransfer @Username = N'admin', @SourceTable = N'GRADES', @TargetTable = N'COURSE';
END TRY
BEGIN CATCH
    PRINT 'Expected Flow Control Block (Secret -> Unclassified): ' + ERROR_MESSAGE();
END CATCH

-- Test 3.2: Valid upward/same-level flow from STUDENT (1) to GRADES (2) (SHOULD SUCCEED)
EXEC dbo.sp_FlowControl_CheckTransfer @Username = N'admin', @SourceTable = N'STUDENT', @TargetTable = N'GRADES';

-- Test 3.3: GUI Flow Restrictions (Bonus +2)
EXEC dbo.sp_GetGUIFlowRestrictions @ClassificationLevel = 2; -- Secret: AllowExport=0, AllowCopyPaste=0
EXEC dbo.sp_GetGUIFlowRestrictions @ClassificationLevel = 0; -- Unclassified: AllowExport=1, AllowCopyPaste=1

-- View Flow Audit Log
SELECT * FROM dbo.FLOW_AUDIT_LOG;
GO
