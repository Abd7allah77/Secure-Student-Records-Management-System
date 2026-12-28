# SRMS - Secure Student Records Management System (Final Package)

| Folder | What is inside |
|---|---|
| `01_Database/` | SQL scripts 01-08 - run in numeric order (or `.\Run_All_Scripts.ps1`) |
| `02_GUI_Source/` | `SRMS_GUI.sln` - C# .NET 8 Windows Forms app |
| `03_Backup/` | `SecureStudentDB.bak` + `Restore_SecureStudentDB.sql` |
| `04_Documentation/` | `SRMS_Documentation.docx` (slide bullets 1-10, screenshots, test summary) + images |
| `05_Tests/` | T1/T2/T3 test scripts and `results/` with real output |

## Quick start
1. SQL Server (Express OK). Run the scripts: `.\Run_All_Scripts.ps1 -Server "localhost\SQLEXPRESS"`
   (or restore the backup: edit `@Bak` in `03_Backup\Restore_SecureStudentDB.sql`).
2. Open `02_GUI_Source\SRMS_GUI.sln` in Visual Studio 2022 (.NET 8 desktop workload), press F5.
3. On the login screen confirm the server name, pick a Quick Fill account.

Demo accounts: admin, instructor1, ta1, student1, guest1 (sample passwords are listed in the documentation, Appendix A - change them for real use).

Tests: run `05_Tests\T1..T3` after the scripts. T3 changes data (guest1 becomes Student) - use a test copy.

Backup note: after restoring on another machine the AES keys need the OPEN MASTER KEY step already included in the restore script.
