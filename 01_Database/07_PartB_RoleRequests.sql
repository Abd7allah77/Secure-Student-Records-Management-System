/* ============================================================================
   Secure Student Records Management System (SRMS)
   Part B: Role Upgrade Request Workflow (10 Marks)
   Target Database: SecureStudentDB (Microsoft SQL Server / T-SQL)
   Owner: Omar Hany
   ============================================================================
   GUI INTEGRATION CONTRACT (for Amr's Visual Studio Solution):
   ----------------------------------------------------------------------------
   1. Screen 1 — "Request Role Upgrade" (Accessible by Student, TA, Guest)
      - Submit a request:
          EXEC dbo.sp_SubmitRoleRequest
              @Username      = @CurrentUser,   -- NVARCHAR(50)
              @RequestedRole = @TargetRole,    -- NVARCHAR(20): 'Student'|'TA'|'Instructor'
              @Reason        = @ReasonText,    -- NVARCHAR(500), required
              @Comments      = @CommentsText;  -- NVARCHAR(1000), optional (NULL allowed)
        Returns: RequestID, Username, CurrentRole, RequestedRole, Reason,
                 Comments, Status, DateSubmitted

      - View caller's own request history / status:
          EXEC dbo.sp_GetMyRoleRequests
              @Username = @CurrentUser;
        Returns: RequestID, Username, CurrentRole, RequestedRole, Reason,
                 Comments, Status, DateSubmitted, ReviewedBy, ReviewedAt, AdminNotes

   2. Screen 2 — "Pending Role Requests" (Admin Dashboard only)
      - Load pending requests table:
          EXEC dbo.sp_GetPendingRoleRequests
              @AdminUsername = @CurrentUser;
        Returns: RequestID, Username, CurrentRole, RequestedRole, Reason,
                 Comments, DateSubmitted, Status

      - Approve or Deny a request:
          EXEC dbo.sp_ApproveRoleRequest
              @AdminUsername = @CurrentUser,
              @RequestID     = @SelectedRequestID,
              @AdminNotes    = @OptionalNotes; -- NULL allowed

          EXEC dbo.sp_DenyRoleRequest
              @AdminUsername = @CurrentUser,
              @RequestID     = @SelectedRequestID,
              @AdminNotes    = @OptionalNotes; -- NULL allowed

          (Or call dbo.sp_ReviewRoleRequest directly with @Decision = N'Approved'|N'Denied')
        Returns: RequestID, Username, PreviousRole, RequestedRole, Status,
                 ReviewedBy, ReviewedAt, AdminNotes, CurrentUsersRole,
                 CurrentClearanceLevel

   ERROR CODES:
      51001 - User does not exist in dbo.USERS
      51002 - Reason / justification is required
      51003 - Invalid role upgrade path (only Guest->Student, Student->TA, TA->Instructor)
      51004 - User already has a Pending role upgrade request
      51005 - Access denied: caller is not an Admin
      51006 - Invalid decision (must be 'Approved' or 'Denied')
      51007 - Role request not found
      51008 - Request has already been reviewed (not Pending)
      51009 - Admin cannot approve or deny their own role request
   ============================================================================ */

USE SecureStudentDB;
GO

/* ----------------------------------------------------------------------------
   1. TABLE: dbo.RoleRequests
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.RoleRequests', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.RoleRequests
    (
        RequestID     INT            IDENTITY(1,1) NOT NULL,
        Username      NVARCHAR(50)   NOT NULL,
        CurrentRole   NVARCHAR(20)   NOT NULL,
        RequestedRole NVARCHAR(20)   NOT NULL,
        Reason        NVARCHAR(500)  NOT NULL,
        Comments      NVARCHAR(1000) NULL,
        [Status]      NVARCHAR(20)   NOT NULL
            CONSTRAINT DF_RoleRequests_Status DEFAULT (N'Pending'),
        DateSubmitted DATETIME2(0)   NOT NULL
            CONSTRAINT DF_RoleRequests_DateSubmitted DEFAULT (SYSDATETIME()),
        ReviewedBy    NVARCHAR(50)   NULL,
        ReviewedAt    DATETIME2(0)   NULL,
        AdminNotes    NVARCHAR(500)  NULL,

        CONSTRAINT PK_RoleRequests PRIMARY KEY (RequestID),
        CONSTRAINT FK_RoleRequests_USERS
            FOREIGN KEY (Username) REFERENCES dbo.USERS(Username),
        CONSTRAINT FK_RoleRequests_ReviewedBy
            FOREIGN KEY (ReviewedBy) REFERENCES dbo.USERS(Username),
        CONSTRAINT CK_RoleRequests_CurrentRole
            CHECK (CurrentRole IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')),
        CONSTRAINT CK_RoleRequests_RequestedRole
            CHECK (RequestedRole IN (N'Admin', N'Instructor', N'TA', N'Student', N'Guest')),
        CONSTRAINT CK_RoleRequests_Reason_NotEmpty
            CHECK (LEN(LTRIM(RTRIM(Reason))) > 0),
        CONSTRAINT CK_RoleRequests_Status
            CHECK ([Status] IN (N'Pending', N'Approved', N'Denied')),
        CONSTRAINT CK_RoleRequests_DifferentRole
            CHECK (CurrentRole <> RequestedRole)
    );
END
GO

/* ----------------------------------------------------------------------------
   2. INDEXES
   ---------------------------------------------------------------------------- */
IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'UX_RoleRequests_OnePendingPerUser'
      AND object_id = OBJECT_ID(N'dbo.RoleRequests')
)
BEGIN
    CREATE UNIQUE INDEX UX_RoleRequests_OnePendingPerUser
        ON dbo.RoleRequests(Username)
        WHERE [Status] = N'Pending';
END
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_RoleRequests_Status_DateSubmitted'
      AND object_id = OBJECT_ID(N'dbo.RoleRequests')
)
BEGIN
    CREATE INDEX IX_RoleRequests_Status_DateSubmitted
        ON dbo.RoleRequests([Status], DateSubmitted DESC);
END
GO

/* ----------------------------------------------------------------------------
   3. STORED PROCEDURE: dbo.sp_SubmitRoleRequest
   Allows lower-privileged users to submit an upgrade request without altering
   dbo.USERS.Role directly.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_SubmitRoleRequest
    @Username      NVARCHAR(50),
    @RequestedRole NVARCHAR(20),
    @Reason        NVARCHAR(500),
    @Comments      NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @CurrentRole NVARCHAR(20);
    DECLARE @TrimmedReason NVARCHAR(500) = LTRIM(RTRIM(ISNULL(@Reason, N'')));
    DECLARE @TrimmedRequestedRole NVARCHAR(20) = LTRIM(RTRIM(ISNULL(@RequestedRole, N'')));
    DECLARE @NewRequestID INT;

    SELECT @CurrentRole = u.[Role]
    FROM dbo.USERS AS u
    WHERE u.Username = @Username;

    IF @CurrentRole IS NULL
    BEGIN
        THROW 51001, N'User does not exist in dbo.USERS.', 1;
    END

    IF LEN(@TrimmedReason) = 0
    BEGIN
        THROW 51002, N'A reason/justification is required to submit a role upgrade request.', 1;
    END

    /* Enforce controlled single-step privilege escalation paths only.
       Direct escalation to Admin or downgrades/same-role requests are blocked. */
    IF NOT (
        (@CurrentRole = N'Guest'   AND @TrimmedRequestedRole = N'Student') OR
        (@CurrentRole = N'Student' AND @TrimmedRequestedRole = N'TA')      OR
        (@CurrentRole = N'TA'      AND @TrimmedRequestedRole = N'Instructor')
    )
    BEGIN
        THROW 51003, N'Invalid role upgrade path. Allowed upgrades: Guest -> Student, Student -> TA, TA -> Instructor.', 1;
    END

    IF EXISTS
    (
        SELECT 1
        FROM dbo.RoleRequests AS r
        WHERE r.Username = @Username
          AND r.[Status] = N'Pending'
    )
    BEGIN
        THROW 51004, N'You already have a pending role upgrade request awaiting Admin review.', 1;
    END

    INSERT INTO dbo.RoleRequests
        (Username, CurrentRole, RequestedRole, Reason, Comments, [Status], DateSubmitted)
    VALUES
        (@Username, @CurrentRole, @TrimmedRequestedRole, @TrimmedReason, NULLIF(LTRIM(RTRIM(@Comments)), N''), N'Pending', SYSDATETIME());

    SET @NewRequestID = SCOPE_IDENTITY();

    SELECT
        r.RequestID,
        r.Username,
        r.CurrentRole,
        r.RequestedRole,
        r.Reason,
        r.Comments,
        r.[Status],
        r.DateSubmitted
    FROM dbo.RoleRequests AS r
    WHERE r.RequestID = @NewRequestID;
END
GO

/* ----------------------------------------------------------------------------
   4. STORED PROCEDURE: dbo.sp_GetMyRoleRequests
   Returns only the calling user's own role upgrade requests.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_GetMyRoleRequests
    @Username NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.USERS WHERE Username = @Username)
    BEGIN
        THROW 51001, N'User does not exist in dbo.USERS.', 1;
    END

    SELECT
        r.RequestID,
        r.Username,
        r.CurrentRole,
        r.RequestedRole,
        r.Reason,
        r.Comments,
        r.[Status],
        r.DateSubmitted,
        r.ReviewedBy,
        r.ReviewedAt,
        r.AdminNotes
    FROM dbo.RoleRequests AS r
    WHERE r.Username = @Username
    ORDER BY r.DateSubmitted DESC, r.RequestID DESC;
END
GO

/* ----------------------------------------------------------------------------
   5. STORED PROCEDURE: dbo.sp_GetPendingRoleRequests
   Admin-only procedure returning all pending requests for the Admin GUI.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_GetPendingRoleRequests
    @AdminUsername NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.USERS AS u
        WHERE u.Username = @AdminUsername
          AND u.[Role] = N'Admin'
    )
    BEGIN
        THROW 51005, N'Access denied: only an Admin can view pending role requests.', 1;
    END

    SELECT
        r.RequestID,
        r.Username,
        r.CurrentRole,
        r.RequestedRole,
        r.Reason,
        r.Comments,
        r.DateSubmitted,
        r.[Status]
    FROM dbo.RoleRequests AS r
    WHERE r.[Status] = N'Pending'
    ORDER BY r.DateSubmitted ASC, r.RequestID ASC;
END
GO

/* ----------------------------------------------------------------------------
   6. STORED PROCEDURE: dbo.sp_ReviewRoleRequest
   Admin-only transactional approval/denial of a pending role request.
   ---------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ReviewRoleRequest
    @AdminUsername NVARCHAR(50),
    @RequestID     INT,
    @Decision      NVARCHAR(20),
    @AdminNotes    NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @TrimmedDecision NVARCHAR(20) = LTRIM(RTRIM(ISNULL(@Decision, N'')));
    DECLARE @RequestUsername NVARCHAR(50);
    DECLARE @RequestedRole NVARCHAR(20);
    DECLARE @CurrentStatus NVARCHAR(20);
    DECLARE @NewClearanceLevel INT;

    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.USERS AS u
        WHERE u.Username = @AdminUsername
          AND u.[Role] = N'Admin'
    )
    BEGIN
        THROW 51005, N'Access denied: only an Admin can approve or deny role requests.', 1;
    END

    IF @TrimmedDecision NOT IN (N'Approved', N'Denied')
    BEGIN
        THROW 51006, N'Invalid decision. Decision must be ''Approved'' or ''Denied''.', 1;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT
            @RequestUsername = r.Username,
            @RequestedRole   = r.RequestedRole,
            @CurrentStatus   = r.[Status]
        FROM dbo.RoleRequests AS r WITH (UPDLOCK, HOLDLOCK)
        WHERE r.RequestID = @RequestID;

        IF @RequestUsername IS NULL
        BEGIN
            THROW 51007, N'Role upgrade request not found.', 1;
        END

        IF @CurrentStatus <> N'Pending'
        BEGIN
            THROW 51008, N'This role upgrade request has already been reviewed.', 1;
        END

        IF @RequestUsername = @AdminUsername
        BEGIN
            THROW 51009, N'An Admin cannot approve or deny their own role upgrade request.', 1;
        END

        IF @TrimmedDecision = N'Approved'
        BEGIN
            /* Clearance mapping matching Person 1 starter schema:
               0 = Unclassified/Public (Guest)
               1 = Confidential (Student / TA) -- adjust TA to 2 if security team maps TA to Secret
               2 = Secret (Instructor)
               3 = Top Secret (Admin) */
            SET @NewClearanceLevel = CASE @RequestedRole
                WHEN N'Guest'      THEN 0
                WHEN N'Student'    THEN 1
                WHEN N'TA'         THEN 1
                WHEN N'Instructor' THEN 2
                WHEN N'Admin'      THEN 3
                ELSE 1
            END;

            UPDATE dbo.USERS
            SET [Role]         = @RequestedRole,
                ClearanceLevel = @NewClearanceLevel
            WHERE Username = @RequestUsername;

            /* NOTE FOR TEAM INTEGRATION (Ali & Abdel-Rahman):
               If your RBAC implementation maps each application user to an actual
               SQL Server database user/role (instead of app-level role checks only),
               uncomment and adapt the dynamic ALTER ROLE statements below to move
               @RequestUsername from their old SQL role to @RequestedRole.
               Example:
                 DECLARE @Sql NVARCHAR(MAX);
                 SET @Sql = N'ALTER ROLE ' + QUOTENAME(@RequestedRole) + N' ADD MEMBER ' + QUOTENAME(@RequestUsername) + N';';
                 EXEC sys.sp_executesql @Sql;
            */
        END

        UPDATE dbo.RoleRequests
        SET [Status]   = @TrimmedDecision,
            ReviewedBy = @AdminUsername,
            ReviewedAt = SYSDATETIME(),
            AdminNotes = NULLIF(LTRIM(RTRIM(@AdminNotes)), N'')
        WHERE RequestID = @RequestID;

        COMMIT TRANSACTION;

        SELECT
            r.RequestID,
            r.Username,
            r.CurrentRole     AS PreviousRole,
            r.RequestedRole,
            r.[Status],
            r.ReviewedBy,
            r.ReviewedAt,
            r.AdminNotes,
            u.[Role]          AS CurrentUsersRole,
            u.ClearanceLevel  AS CurrentClearanceLevel
        FROM dbo.RoleRequests AS r
        INNER JOIN dbo.USERS AS u
            ON u.Username = r.Username
        WHERE r.RequestID = @RequestID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* ----------------------------------------------------------------------------
   7. CONVENIENCE WRAPPERS: dbo.sp_ApproveRoleRequest & dbo.sp_DenyRoleRequest
   ---------------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE dbo.sp_ApproveRoleRequest
    @AdminUsername NVARCHAR(50),
    @RequestID     INT,
    @AdminNotes    NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.sp_ReviewRoleRequest
        @AdminUsername = @AdminUsername,
        @RequestID     = @RequestID,
        @Decision      = N'Approved',
        @AdminNotes    = @AdminNotes;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DenyRoleRequest
    @AdminUsername NVARCHAR(50),
    @RequestID     INT,
    @AdminNotes    NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    EXEC dbo.sp_ReviewRoleRequest
        @AdminUsername = @AdminUsername,
        @RequestID     = @RequestID,
        @Decision      = N'Denied',
        @AdminNotes    = @AdminNotes;
END
GO

/* ----------------------------------------------------------------------------
   8. CONDITIONAL RBAC PERMISSIONS
   Safe to run before Ali & Abdel-Rahman create the SQL roles. Once the roles
   exist in SecureStudentDB, re-running this block applies GRANT / DENY rules.
   Note: If the security team uses prefixed role names (e.g., Role_Admin),
   update the principal names below before running.
   ---------------------------------------------------------------------------- */
IF DATABASE_PRINCIPAL_ID(N'Admin') IS NOT NULL
BEGIN
    GRANT SELECT, INSERT, UPDATE ON OBJECT::dbo.RoleRequests TO [Admin];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetPendingRoleRequests TO [Admin];
    GRANT EXECUTE ON OBJECT::dbo.sp_ReviewRoleRequest      TO [Admin];
    GRANT EXECUTE ON OBJECT::dbo.sp_ApproveRoleRequest     TO [Admin];
    GRANT EXECUTE ON OBJECT::dbo.sp_DenyRoleRequest        TO [Admin];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetMyRoleRequests      TO [Admin];
END

IF DATABASE_PRINCIPAL_ID(N'Instructor') IS NOT NULL
BEGIN
    DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.RoleRequests TO [Instructor];
    DENY EXECUTE ON OBJECT::dbo.sp_GetPendingRoleRequests TO [Instructor];
    DENY EXECUTE ON OBJECT::dbo.sp_ReviewRoleRequest      TO [Instructor];
    DENY EXECUTE ON OBJECT::dbo.sp_ApproveRoleRequest     TO [Instructor];
    DENY EXECUTE ON OBJECT::dbo.sp_DenyRoleRequest        TO [Instructor];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetMyRoleRequests     TO [Instructor];
END

IF DATABASE_PRINCIPAL_ID(N'TA') IS NOT NULL
BEGIN
    DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.RoleRequests TO [TA];
    DENY EXECUTE ON OBJECT::dbo.sp_GetPendingRoleRequests TO [TA];
    DENY EXECUTE ON OBJECT::dbo.sp_ReviewRoleRequest      TO [TA];
    DENY EXECUTE ON OBJECT::dbo.sp_ApproveRoleRequest     TO [TA];
    DENY EXECUTE ON OBJECT::dbo.sp_DenyRoleRequest        TO [TA];
    GRANT EXECUTE ON OBJECT::dbo.sp_SubmitRoleRequest     TO [TA];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetMyRoleRequests     TO [TA];
END

IF DATABASE_PRINCIPAL_ID(N'Student') IS NOT NULL
BEGIN
    DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.RoleRequests TO [Student];
    DENY EXECUTE ON OBJECT::dbo.sp_GetPendingRoleRequests TO [Student];
    DENY EXECUTE ON OBJECT::dbo.sp_ReviewRoleRequest      TO [Student];
    DENY EXECUTE ON OBJECT::dbo.sp_ApproveRoleRequest     TO [Student];
    DENY EXECUTE ON OBJECT::dbo.sp_DenyRoleRequest        TO [Student];
    GRANT EXECUTE ON OBJECT::dbo.sp_SubmitRoleRequest     TO [Student];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetMyRoleRequests     TO [Student];
END

IF DATABASE_PRINCIPAL_ID(N'Guest') IS NOT NULL
BEGIN
    DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.RoleRequests TO [Guest];
    DENY EXECUTE ON OBJECT::dbo.sp_GetPendingRoleRequests TO [Guest];
    DENY EXECUTE ON OBJECT::dbo.sp_ReviewRoleRequest      TO [Guest];
    DENY EXECUTE ON OBJECT::dbo.sp_ApproveRoleRequest     TO [Guest];
    DENY EXECUTE ON OBJECT::dbo.sp_DenyRoleRequest        TO [Guest];
    GRANT EXECUTE ON OBJECT::dbo.sp_SubmitRoleRequest     TO [Guest];
    GRANT EXECUTE ON OBJECT::dbo.sp_GetMyRoleRequests     TO [Guest];
END
GO
