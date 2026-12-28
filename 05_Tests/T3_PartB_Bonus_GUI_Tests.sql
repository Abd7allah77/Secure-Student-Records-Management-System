/* SRMS - Test cases: Part B (Role Requests) + GUI-facing procedures + Bonus No-Write-Down.
   Run after 01..08. Changes data (guest1 becomes Student) - use on a test copy. */
USE SecureStudentDB;
GO
PRINT '=== PART B: ROLE UPGRADE WORKFLOW ===';
EXEC dbo.sp_SubmitRoleRequest @Username=N'guest1', @RequestedRole=N'Student', @Reason=N'I enrolled this term', @Comments=NULL;   -- OK (Pending)
BEGIN TRY EXEC dbo.sp_SubmitRoleRequest N'guest1', N'Student', N'again'; END TRY BEGIN CATCH PRINT 'Expected 51004 (duplicate pending): ' + ERROR_MESSAGE(); END CATCH
BEGIN TRY EXEC dbo.sp_SubmitRoleRequest N'student1', N'Instructor', N'skip a level'; END TRY BEGIN CATCH PRINT 'Expected 51003 (invalid path): ' + ERROR_MESSAGE(); END CATCH
BEGIN TRY EXEC dbo.sp_SubmitRoleRequest N'student1', N'TA', N'   '; END TRY BEGIN CATCH PRINT 'Expected 51002 (reason required): ' + ERROR_MESSAGE(); END CATCH
BEGIN TRY EXEC dbo.sp_GetPendingRoleRequests @AdminUsername=N'student1'; END TRY BEGIN CATCH PRINT 'Expected 51005 (non-admin): ' + ERROR_MESSAGE(); END CATCH
EXEC dbo.sp_SubmitRoleRequest @Username=N'student1', @RequestedRole=N'TA', @Reason=N'Assist in Database Security labs';
EXEC dbo.sp_GetPendingRoleRequests @AdminUsername=N'admin';
DECLARE @g INT = (SELECT TOP 1 RequestID FROM dbo.RoleRequests WHERE Username=N'guest1' AND Status=N'Pending');
DECLARE @s INT = (SELECT TOP 1 RequestID FROM dbo.RoleRequests WHERE Username=N'student1' AND Status=N'Pending');
EXEC dbo.sp_ApproveRoleRequest @AdminUsername=N'admin', @RequestID=@g, @AdminNotes=N'Verified';   -- guest1 -> Student, clearance 1
BEGIN TRY EXEC dbo.sp_ApproveRoleRequest N'admin', @g; END TRY BEGIN CATCH PRINT 'Expected 51008 (already reviewed): ' + ERROR_MESSAGE(); END CATCH
EXEC dbo.sp_DenyRoleRequest @AdminUsername=N'admin', @RequestID=@s, @AdminNotes=N'Not this term';
EXEC dbo.sp_GetMyRoleRequests @Username=N'student1';
SELECT Username,[Role],ClearanceLevel FROM dbo.USERS WHERE Username IN (N'guest1',N'student1');
GO
PRINT '=== BONUS: NO WRITE DOWN (GUI procedure) ===';
BEGIN TRY EXEC dbo.sp_UpdateCoursePublicInfo @Username=N'instructor1', @CourseID=1, @PublicInfo=N'leak'; END TRY BEGIN CATCH PRINT 'Expected NWD Block: ' + ERROR_MESSAGE(); END CATCH
SELECT TOP 5 * FROM dbo.SECURITY_AUDIT_LOG ORDER BY AuditID DESC;
GO
PRINT '=== GUI-FACING PROCEDURES ===';
EXEC dbo.sp_Student_ViewMyGrades @Username=N'student1';
EXEC dbo.sp_ManageAttendance @Username=N'ta1', @StudentID=1, @CourseID=1, @Status=1;   -- TA assigned to course 1: OK
BEGIN TRY EXEC dbo.sp_ManageAttendance N'ta1', 1, 3, 1; END TRY BEGIN CATCH PRINT 'Expected RBAC Block (TA not assigned to course 3): ' + ERROR_MESSAGE(); END CATCH
EXEC dbo.sp_ViewAttendance @Username=N'ta1';
EXEC dbo.sp_Admin_GetAllUsers @AdminUsername=N'admin';
GO
