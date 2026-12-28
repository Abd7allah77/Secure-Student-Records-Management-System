/* Restore SecureStudentDB from SecureStudentDB.bak.  EDIT @Bak below, then run in SSMS (master).
   If SecureStudentDB already exists on your server this fails on purpose (it will not overwrite it);
   rename/drop the old one first or change @NewDb. */
USE master;
GO
DECLARE @Bak   NVARCHAR(400) = N'C:\SRMS\SecureStudentDB.bak';
DECLARE @NewDb SYSNAME       = N'SecureStudentDB';
DECLARE @Data  NVARCHAR(400) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS NVARCHAR(400));
DECLARE @Log   NVARCHAR(400) = CAST(SERVERPROPERTY('InstanceDefaultLogPath')  AS NVARCHAR(400));
DECLARE @sql NVARCHAR(MAX) =
  N'RESTORE DATABASE ' + QUOTENAME(@NewDb) + N' FROM DISK = N''' + @Bak + N''' WITH ' +
  N'MOVE N''SecureStudentDB_Pkg''     TO N''' + @Data + @NewDb + N'.mdf'', ' +
  N'MOVE N''SecureStudentDB_Pkg_log'' TO N''' + @Log  + @NewDb + N'_log.ldf'', STATS = 10;';
EXEC sys.sp_executesql @sql;
GO
/* Needed once on a DIFFERENT machine so AES decryption works (key hierarchy is protected by this password). */
USE SecureStudentDB;   -- change if you used another @NewDb
OPEN MASTER KEY DECRYPTION BY PASSWORD = N'Ch@nge_This_Str0ng_MasterKey_2026!';
ALTER MASTER KEY ADD ENCRYPTION BY SERVICE MASTER KEY;
CLOSE MASTER KEY;
GO
EXEC dbo.sp_Login @Username = N'student1', @PlainPassword = N'ChangeThisStudentPassword!';  -- sanity check
GO
