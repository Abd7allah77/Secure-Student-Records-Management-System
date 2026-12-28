/* ============================================================================
   SRMS - Part A: Flow Control
   Database: SecureStudentDB
   Description:
     - Prevents downward data flow:
         Top Secret (3) -> Secret (2) / Confidential (1) / Unclassified (0) [BLOCKED]
         Secret (2)     -> Confidential (1) / Unclassified (0)              [BLOCKED]
     - Logs blocked flow attempts to dbo.FLOW_AUDIT_LOG
     - Provides GUI Flow Restriction flags (Bonus +2: Block Export & Copy/Paste)
   ============================================================================ */

USE SecureStudentDB;
GO

/* ----------------------------------------------------------------------------
   1. FLOW AUDIT LOG TABLE
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.FLOW_AUDIT_LOG', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.FLOW_AUDIT_LOG
    (
        LogID       INT IDENTITY(1,1) PRIMARY KEY,
        Username    NVARCHAR(50) NOT NULL,
        SourceLevel INT NOT NULL,
        TargetLevel INT NOT NULL,
        ActionTaken NVARCHAR(20) NOT NULL, -- 'ALLOWED' or 'BLOCKED'
        Reason      NVARCHAR(255) NULL,
        EventTime   DATETIME2(0) NOT NULL DEFAULT (SYSDATETIME())
    );
END
GO

/* ----------------------------------------------------------------------------
   2. PREVENT DOWN-FLOW STORED PROCEDURE
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sp_FlowControl_CheckTransfer', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_FlowControl_CheckTransfer;
GO

CREATE PROCEDURE dbo.sp_FlowControl_CheckTransfer
    @Username    NVARCHAR(50),
    @SourceTable NVARCHAR(50),
    @TargetTable NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @SourceLevel INT = CASE UPPER(@SourceTable)
        WHEN N'COURSE'     THEN 0
        WHEN N'STUDENT'    THEN 1
        WHEN N'INSTRUCTOR' THEN 1
        WHEN N'GRADES'     THEN 2
        WHEN N'ATTENDANCE' THEN 2
        WHEN N'USERS'      THEN 3
        ELSE -1
    END;

    DECLARE @TargetLevel INT = CASE UPPER(@TargetTable)
        WHEN N'COURSE'     THEN 0
        WHEN N'STUDENT'    THEN 1
        WHEN N'INSTRUCTOR' THEN 1
        WHEN N'GRADES'     THEN 2
        WHEN N'ATTENDANCE' THEN 2
        WHEN N'USERS'      THEN 3
        ELSE -1
    END;

    IF @SourceLevel = -1 OR @TargetLevel = -1
    BEGIN
        RAISERROR(N'FLOW CONTROL ERROR: Invalid source or target table.', 16, 1);
        RETURN;
    END

    -- Block any downward flow (SourceLevel > TargetLevel)
    IF @SourceLevel > @TargetLevel
    BEGIN
        INSERT INTO dbo.FLOW_AUDIT_LOG (Username, SourceLevel, TargetLevel, ActionTaken, Reason)
        VALUES (@Username, @SourceLevel, @TargetLevel, N'BLOCKED',
                N'Illegal downward flow from ' + @SourceTable + N' to ' + @TargetTable);

        RAISERROR(N'FLOW CONTROL BLOCKED: Cannot move data from %s (Level %d) down to %s (Level %d).',
                  16, 1, @SourceTable, @SourceLevel, @TargetTable, @TargetLevel);
        RETURN;
    END

    INSERT INTO dbo.FLOW_AUDIT_LOG (Username, SourceLevel, TargetLevel, ActionTaken, Reason)
    VALUES (@Username, @SourceLevel, @TargetLevel, N'ALLOWED',
            N'Valid flow from ' + @SourceTable + N' to ' + @TargetTable);

    SELECT N'ALLOWED' AS FlowStatus, @SourceLevel AS SourceLevel, @TargetLevel AS TargetLevel;
END;
GO

/* ----------------------------------------------------------------------------
   3. GUI FLOW RESTRICTIONS HELPER (Bonus +2)
      - Block export/download/save/print of Secret (2) / Top Secret (3) data
      - Disable copy/paste for Secret (2) / Top Secret (3) panels
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'dbo.sp_GetGUIFlowRestrictions', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_GetGUIFlowRestrictions;
GO

CREATE PROCEDURE dbo.sp_GetGUIFlowRestrictions
    @ClassificationLevel INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        @ClassificationLevel AS ClassificationLevel,
        CASE WHEN @ClassificationLevel >= 2 THEN 0 ELSE 1 END AS AllowExport,
        CASE WHEN @ClassificationLevel >= 2 THEN 0 ELSE 1 END AS AllowPrint,
        CASE WHEN @ClassificationLevel >= 2 THEN 0 ELSE 1 END AS AllowCopyPaste;
END;
GO
