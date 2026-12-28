using System;
using System.Data;
using System.Drawing;
using System.IO;
using System.Text;
using System.Windows.Forms;
using Microsoft.Data.SqlClient;

namespace SRMS_GUI
{
    public class MainDashboardForm : Form
    {
        private readonly UserSession _user;
        private readonly TabControl tabs = new();

        // Tab 1: Courses + Bonus No Write Down (NWD) Demonstration
        private readonly DataGridView gridCourses = new();
        private readonly Button btnExportCourses = new();
        private readonly TextBox txtCourseIdNwd = new();
        private readonly TextBox txtPublicInfoNwd = new();
        private readonly Button btnUpdatePublicInfo = new();

        // Tab 2: Records (Grades, Attendance, Profiles, TA Assigned Students)
        private readonly DataGridView gridRecords = new();
        private readonly Label lblClassificationBanner = new();
        private readonly TextBox txtFilterStudentId = new();
        private readonly Button btnViewGrades = new();
        private readonly Button btnViewAttendance = new();
        private readonly Button btnMyGrades = new();
        private readonly Button btnMyProfile = new();
        private readonly Button btnMyAttendance = new();
        private readonly Button btnTaStudents = new();
        private readonly Button btnExportRecords = new();
        private readonly Button btnCopyAttempt = new();

        // Write controls for Grades & Attendance
        private readonly TextBox txtRecStudentId = new();
        private readonly TextBox txtRecCourseId = new();
        private readonly TextBox txtRecValue = new();
        private readonly CheckBox chkPresent = new();
        private readonly Button btnSaveGrade = new();
        private readonly Button btnSaveAttendance = new();

        // Tab 3: Inference Control (Query Set Size >= 3)
        private readonly ComboBox cmbStatType = new();
        private readonly TextBox txtStatParam = new();
        private readonly Button btnRunStat = new();
        private readonly DataGridView gridStats = new();

        // Tab 4: Admin User & Role Management
        private readonly DataGridView gridUsers = new();
        private readonly TextBox txtNewUser = new();
        private readonly TextBox txtNewPass = new();
        private readonly ComboBox cmbNewRole = new();
        private readonly NumericUpDown numNewClearance = new();
        private readonly Button btnRegisterUser = new();
        private readonly TextBox txtEditRoleUser = new();
        private readonly ComboBox cmbEditRole = new();
        private readonly NumericUpDown numEditClearance = new();
        private readonly Button btnUpdateRole = new();

        // Tab 5: Part B - Request Role Upgrade (Student / TA / Guest)
        private readonly ComboBox cmbRequestedRole = new();
        private readonly TextBox txtReason = new();
        private readonly TextBox txtComments = new();
        private readonly Button btnSubmitRequest = new();
        private readonly Button btnRefreshMyRequests = new();
        private readonly DataGridView gridMyRequests = new();

        // Tab 6: Part B - Admin Pending Role Requests
        private readonly DataGridView gridPendingRequests = new();
        private readonly TextBox txtAdminNotes = new();
        private readonly Button btnRefreshPending = new();
        private readonly Button btnApprove = new();
        private readonly Button btnDeny = new();

        private TabPage tabCourses = null!;
        private TabPage tabRecords = null!;
        private TabPage tabStats = null!;
        private TabPage tabAdminUsers = null!;
        private TabPage tabRoleRequest = null!;
        private TabPage tabPendingApprovals = null!;

        private bool _currentGridIsSecret = false;

        public MainDashboardForm()
        {
            _user = SessionContext.CurrentUser ?? throw new InvalidOperationException("No active user session.");
            Text = $"SRMS Security Portal — {_user.Username} | Role: {_user.Role} | Clearance: {_user.ClearanceLabel}";
            Size = new Size(1120, 720);
            StartPosition = FormStartPosition.CenterScreen;

            BuildLayout();
            ApplyRoleAndMlsPermissions();
            LoadPublicCourses();
        }

        private void BuildLayout()
        {
            var topBar = new Panel { Dock = DockStyle.Top, Height = 46, BackColor = Color.FromArgb(24, 54, 96) };
            var lblHeader = new Label
            {
                Text = $"USER: {_user.Username}    |    ROLE: {_user.Role}    |    MLS CLEARANCE: {_user.ClearanceLabel}",
                ForeColor = Color.White,
                Font = new Font("Segoe UI", 9.5f, FontStyle.Bold),
                Location = new Point(16, 13),
                Size = new Size(880, 22)
            };

            var btnLogout = new Button
            {
                Text = "Sign Out",
                BackColor = Color.White,
                ForeColor = Color.FromArgb(24, 54, 96),
                FlatStyle = FlatStyle.Flat,
                Location = new Point(995, 9),
                Size = new Size(95, 28)
            };
            btnLogout.Click += (_, _) => Close();

            topBar.Controls.AddRange(new Control[] { lblHeader, btnLogout });

            tabs.Dock = DockStyle.Fill;
            Controls.Add(tabs);
            Controls.Add(topBar);

            BuildCoursesTab();
            BuildRecordsTab();
            BuildStatsTab();
            BuildAdminUsersTab();
            BuildRoleRequestTab();
            BuildPendingApprovalsTab();
        }

        private void ApplyRoleAndMlsPermissions()
        {
            tabs.TabPages.Clear();
            tabs.TabPages.Add(tabCourses);

            switch (_user.Role)
            {
                case "Admin":
                    tabs.TabPages.Add(tabRecords);
                    tabs.TabPages.Add(tabStats);
                    tabs.TabPages.Add(tabAdminUsers);
                    tabs.TabPages.Add(tabPendingApprovals);
                    btnMyProfile.Visible = false;
                    btnMyAttendance.Visible = false;
                    btnMyGrades.Visible = false;
                    btnTaStudents.Visible = false;
                    LoadAllUsers();
                    LoadPendingRequests();
                    break;

                case "Instructor":
                    tabs.TabPages.Add(tabRecords);
                    tabs.TabPages.Add(tabStats);
                    tabs.TabPages.Add(tabRoleRequest);
                    btnMyProfile.Visible = false;
                    btnMyAttendance.Visible = false;
                    btnMyGrades.Visible = false;
                    btnTaStudents.Visible = false;
                    break;

                case "TA":
                    tabs.TabPages.Add(tabRecords);
                    tabs.TabPages.Add(tabStats);
                    tabs.TabPages.Add(tabRoleRequest);
                    btnViewGrades.Visible = false;
                    btnSaveGrade.Visible = false;
                    btnMyProfile.Visible = false;
                    btnMyAttendance.Visible = false;
                    btnMyGrades.Visible = false;
                    break;

                case "Student":
                    tabs.TabPages.Add(tabRecords);
                    tabs.TabPages.Add(tabStats);
                    tabs.TabPages.Add(tabRoleRequest);
                    btnViewGrades.Visible = false;
                    btnViewAttendance.Visible = false;
                    btnSaveGrade.Visible = false;
                    btnSaveAttendance.Visible = false;
                    btnTaStudents.Visible = false;
                    txtFilterStudentId.Visible = false;
                    txtRecStudentId.Visible = false;
                    txtRecCourseId.Visible = false;
                    txtRecValue.Visible = false;
                    chkPresent.Visible = false;
                    LoadMyRoleRequests();
                    break;

                case "Guest":
                default:
                    tabs.TabPages.Add(tabRoleRequest);
                    LoadMyRoleRequests();
                    break;
            }
        }

        // =========================================================================
        // FLOW CONTROL (Bonus +2): Block Copy/Paste & Export on Secret Panels
        // =========================================================================
        private void SetRecordsSecurityState(bool isSecretData, string bannerText)
        {
            _currentGridIsSecret = isSecretData;
            lblClassificationBanner.Text = bannerText;
            lblClassificationBanner.BackColor = isSecretData ? Color.FromArgb(255, 235, 235) : Color.FromArgb(235, 245, 255);
            lblClassificationBanner.ForeColor = isSecretData ? Color.DarkRed : Color.FromArgb(20, 60, 110);

            bool blockFlow = isSecretData || _user.ClearanceLevel >= 2;

            gridRecords.ClipboardCopyMode = blockFlow
                ? DataGridViewClipboardCopyMode.Disable
                : DataGridViewClipboardCopyMode.EnableWithAutoHeaderText;

            btnExportRecords.Enabled = !blockFlow;
            btnExportRecords.Text = blockFlow ? "Export Blocked (Flow)" : "Export CSV";
        }

        private void GridRecords_KeyDown(object? sender, KeyEventArgs e)
        {
            if ((_currentGridIsSecret || _user.ClearanceLevel >= 2) &&
                e.Control && (e.KeyCode == Keys.C || e.KeyCode == Keys.X || e.KeyCode == Keys.Insert))
            {
                e.SuppressKeyPress = true;
                MessageBox.Show(
                    "FLOW CONTROL BLOCKED (Bonus): Copying classified Secret/Top-Secret data to the clipboard is prohibited.",
                    "Flow Control Violation Blocked",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning);
            }
        }

        private void ExportGridToCsv(DataGridView grid, bool isSecret)
        {
            if (isSecret || _user.ClearanceLevel >= 2)
            {
                MessageBox.Show(
                    "FLOW CONTROL BLOCKED (Bonus): Exporting Secret/Top-Secret records outside the system is prohibited.",
                    "Flow Control Violation Blocked",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning);
                return;
            }

            if (grid.Rows.Count == 0)
            {
                MessageBox.Show("No rows to export.");
                return;
            }

            using var sfd = new SaveFileDialog { Filter = "CSV Files (*.csv)|*.csv", FileName = "SRMS_Unclassified_Export.csv" };
            if (sfd.ShowDialog() != DialogResult.OK) return;

            var sb = new StringBuilder();
            for (int c = 0; c < grid.Columns.Count; c++)
            {
                if (c > 0) sb.Append(',');
                sb.Append('"').Append(grid.Columns[c].HeaderText.Replace("\"", "\"\"")).Append('"');
            }
            sb.AppendLine();

            foreach (DataGridViewRow row in grid.Rows)
            {
                if (row.IsNewRow) continue;
                for (int c = 0; c < grid.Columns.Count; c++)
                {
                    if (c > 0) sb.Append(',');
                    string val = row.Cells[c].Value?.ToString() ?? string.Empty;
                    sb.Append('"').Append(val.Replace("\"", "\"\"")).Append('"');
                }
                sb.AppendLine();
            }

            File.WriteAllText(sfd.FileName, sb.ToString(), Encoding.UTF8);
            MessageBox.Show("Unclassified data exported successfully.", "Export Complete", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }

        // =========================================================================
        // TAB 1: PUBLIC COURSES & BELL-LAPADULA NO WRITE DOWN (BONUS +1) TEST
        // =========================================================================
        private void BuildCoursesTab()
        {
            tabCourses = new TabPage("Public Courses (Unclassified)");

            var btnRefresh = new Button { Text = "Refresh Courses", Location = new Point(15, 14), Size = new Size(130, 28) };
            btnRefresh.Click += (_, _) => LoadPublicCourses();

            btnExportCourses.Text = "Export Public CSV";
            btnExportCourses.Location = new Point(155, 14);
            btnExportCourses.Size = new Size(135, 28);
            btnExportCourses.Click += (_, _) => ExportGridToCsv(gridCourses, false);

            var lblNwd = new Label
            {
                Text = "MLS No-Write-Down Test (Write to Level 0 Unclassified):",
                Font = new Font("Segoe UI", 8.5f, FontStyle.Bold),
                Location = new Point(315, 18),
                Size = new Size(320, 20)
            };
            txtCourseIdNwd.PlaceholderText = "CourseID";
            txtCourseIdNwd.Location = new Point(640, 15);
            txtCourseIdNwd.Size = new Size(70, 24);

            txtPublicInfoNwd.PlaceholderText = "New PublicInfo text...";
            txtPublicInfoNwd.Location = new Point(718, 15);
            txtPublicInfoNwd.Size = new Size(215, 24);

            btnUpdatePublicInfo.Text = "Write Public Info";
            btnUpdatePublicInfo.Location = new Point(940, 14);
            btnUpdatePublicInfo.Size = new Size(135, 28);
            btnUpdatePublicInfo.Click += BtnUpdatePublicInfo_Click;

            gridCourses.Location = new Point(15, 52);
            gridCourses.Size = new Size(1060, 560);
            gridCourses.ReadOnly = true;
            gridCourses.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;

            tabCourses.Controls.AddRange(new Control[]
            {
                btnRefresh, btnExportCourses, lblNwd, txtCourseIdNwd,
                txtPublicInfoNwd, btnUpdatePublicInfo, gridCourses
            });
        }

        private void LoadPublicCourses()
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var da = new SqlDataAdapter(
                    "SELECT CourseID, CourseName, Description, PublicInfo FROM dbo.COURSE", conn);
                var dt = new DataTable();
                da.Fill(dt);
                gridCourses.DataSource = dt;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Database Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }

        private void BtnUpdatePublicInfo_Click(object? sender, EventArgs e)
        {
            if (!int.TryParse(txtCourseIdNwd.Text.Trim(), out int cid) || string.IsNullOrWhiteSpace(txtPublicInfoNwd.Text))
            {
                MessageBox.Show("Enter a valid CourseID and PublicInfo text.");
                return;
            }

            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_UpdateCoursePublicInfo", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = cid;
                cmd.Parameters.Add("@PublicInfo", SqlDbType.NVarChar, -1).Value = txtPublicInfoNwd.Text.Trim();

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("Public course info updated (Clearance 0 allowed).", "Success", MessageBoxButtons.OK, MessageBoxIcon.Information);
                LoadPublicCourses();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Bell-LaPadula MLS Enforcement", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        // =========================================================================
        // TAB 2: RECORDS, AES DECRYPTION, GRADES & ATTENDANCE
        // =========================================================================
        private void BuildRecordsTab()
        {
            tabRecords = new TabPage("Academic Records (RBAC / AES / MLS)");

            lblClassificationBanner.Location = new Point(15, 10);
            lblClassificationBanner.Size = new Size(1060, 26);
            lblClassificationBanner.UseMnemonic = false;   // keep '&' in banner text
            lblClassificationBanner.TextAlign = ContentAlignment.MiddleLeft;
            lblClassificationBanner.Font = new Font("Segoe UI", 9f, FontStyle.Bold);
            lblClassificationBanner.Padding = new Padding(8, 0, 0, 0);

            int y1 = 44;
            btnViewGrades.Text = "View Decrypted Grades";
            btnViewGrades.Location = new Point(15, y1);
            btnViewGrades.Size = new Size(165, 28);
            btnViewGrades.Click += (_, _) => LoadDecryptedGrades();

            txtFilterStudentId.PlaceholderText = "Filter StudentID";
            txtFilterStudentId.Location = new Point(188, y1 + 2);
            txtFilterStudentId.Size = new Size(115, 24);

            btnViewAttendance.Text = "View Attendance";
            btnViewAttendance.Location = new Point(312, y1);
            btnViewAttendance.Size = new Size(130, 28);
            btnViewAttendance.Click += (_, _) => LoadAllAttendance();

            btnMyProfile.Text = "My Profile (AES Phone)";
            btnMyProfile.Location = new Point(15, y1);
            btnMyProfile.Size = new Size(165, 28);
            btnMyProfile.Click += (_, _) => LoadStudentProfile();

            btnMyAttendance.Text = "My Attendance";
            btnMyAttendance.Location = new Point(188, y1);
            btnMyAttendance.Size = new Size(130, 28);
            btnMyAttendance.Click += (_, _) => LoadStudentAttendance();

            btnMyGrades.Text = "My Published Grades";
            btnMyGrades.Location = new Point(326, y1);
            btnMyGrades.Size = new Size(155, 28);
            btnMyGrades.Click += (_, _) => LoadStudentGrades();

            btnTaStudents.Text = "My Assigned Students";
            btnTaStudents.Location = new Point(450, y1);
            btnTaStudents.Size = new Size(160, 28);
            btnTaStudents.Click += (_, _) => LoadTaStudents();

            btnCopyAttempt.Text = "Test Copy Selected";
            btnCopyAttempt.Location = new Point(795, y1);
            btnCopyAttempt.Size = new Size(135, 28);
            btnCopyAttempt.Click += (_, _) =>
            {
                if (_currentGridIsSecret || _user.ClearanceLevel >= 2)
                {
                    MessageBox.Show(
                        "FLOW CONTROL BLOCKED (Bonus): Copy/paste is disabled for Secret / high-classification panels.",
                        "Flow Control Blocked",
                        MessageBoxButtons.OK,
                        MessageBoxIcon.Warning);
                }
                else
                {
                    MessageBox.Show("Copy allowed on Confidential/Unclassified data.", "Flow Control", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
            };

            btnExportRecords.Text = "Export CSV";
            btnExportRecords.Location = new Point(938, y1);
            btnExportRecords.Size = new Size(137, 28);
            btnExportRecords.Click += (_, _) => ExportGridToCsv(gridRecords, _currentGridIsSecret);

            int y2 = 80;
            txtRecStudentId.PlaceholderText = "StudentID";
            txtRecStudentId.Location = new Point(15, y2 + 2);
            txtRecStudentId.Size = new Size(90, 24);

            txtRecCourseId.PlaceholderText = "CourseID";
            txtRecCourseId.Location = new Point(112, y2 + 2);
            txtRecCourseId.Size = new Size(90, 24);

            txtRecValue.PlaceholderText = "Grade (0-100)";
            txtRecValue.Location = new Point(210, y2 + 2);
            txtRecValue.Size = new Size(105, 24);

            btnSaveGrade.Text = "Encrypt && Save Grade";
            btnSaveGrade.Location = new Point(322, y2);
            btnSaveGrade.Size = new Size(155, 28);
            btnSaveGrade.Click += BtnSaveGrade_Click;

            chkPresent.Text = "Present (1)";
            chkPresent.Checked = true;
            chkPresent.Location = new Point(495, y2 + 4);
            chkPresent.Size = new Size(95, 22);

            btnSaveAttendance.Text = "Record Attendance";
            btnSaveAttendance.Location = new Point(595, y2);
            btnSaveAttendance.Size = new Size(145, 28);
            btnSaveAttendance.Click += BtnSaveAttendance_Click;

            gridRecords.Location = new Point(15, 118);
            gridRecords.Size = new Size(1060, 495);
            gridRecords.ReadOnly = true;
            gridRecords.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;
            gridRecords.KeyDown += GridRecords_KeyDown;

            SetRecordsSecurityState(_user.ClearanceLevel >= 2, "Select a record view above. All operations run through SQL Server stored procedures.");

            tabRecords.Controls.AddRange(new Control[]
            {
                lblClassificationBanner, btnViewGrades, txtFilterStudentId, btnViewAttendance,
                btnMyProfile, btnMyAttendance, btnMyGrades, btnTaStudents, btnCopyAttempt,
                btnExportRecords, txtRecStudentId, txtRecCourseId, txtRecValue, btnSaveGrade,
                chkPresent, btnSaveAttendance, gridRecords
            });
        }

        private void ExecuteProcToGrid(string procName, Action<SqlCommand>? addParams, bool isSecret, string banner)
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand(procName, conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                addParams?.Invoke(cmd);

                var dt = new DataTable();
                using var da = new SqlDataAdapter(cmd);
                da.Fill(dt);
                gridRecords.DataSource = dt;
                SetRecordsSecurityState(isSecret, banner);
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Security Policy Enforcement", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void LoadDecryptedGrades()
        {
            ExecuteProcToGrid("dbo.sp_Secure_ViewGrades", cmd =>
            {
                if (int.TryParse(txtFilterStudentId.Text.Trim(), out int sid))
                    cmd.Parameters.Add("@StudentID", SqlDbType.Int).Value = sid;
                else
                    cmd.Parameters.Add("@StudentID", SqlDbType.Int).Value = DBNull.Value;
            }, true, "CLASSIFICATION: SECRET (Level 2) — AES-256 Decrypted Grades | Copy & Export BLOCKED by Flow Control");
        }

        private void LoadAllAttendance()
        {
            ExecuteProcToGrid("dbo.sp_ViewAttendance", cmd =>
            {
                cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = DBNull.Value;
            }, true, "CLASSIFICATION: SECRET (Level 2) — Attendance Records | Copy & Export BLOCKED by Flow Control");
        }

        private void LoadStudentProfile()
        {
            ExecuteProcToGrid("dbo.sp_Secure_ViewOwnProfile", null, false,
                "CLASSIFICATION: CONFIDENTIAL (Level 1) — Student Profile (Phone decrypted via AES-256)");
        }

        private void LoadStudentAttendance()
        {
            ExecuteProcToGrid("dbo.sp_Student_ViewMyAttendance", null, true,
                "CLASSIFICATION: SECRET (Level 2) — Own Attendance Records | Copy & Export BLOCKED");
        }

        private void LoadStudentGrades()
        {
            ExecuteProcToGrid("dbo.sp_Student_ViewMyGrades", null, true,
                "CLASSIFICATION: SECRET (Level 2) — Published Grades (AES Decrypted) | Copy & Export BLOCKED");
        }

        private void LoadTaStudents()
        {
            ExecuteProcToGrid("dbo.sp_TA_ViewMyStudents", null, false,
                "CLASSIFICATION: CONFIDENTIAL (Level 1) — Restricted View (No Phone/DOB/Clearance exposed)");
        }

        private void BtnSaveGrade_Click(object? sender, EventArgs e)
        {
            if (!int.TryParse(txtRecStudentId.Text.Trim(), out int sid) ||
                !int.TryParse(txtRecCourseId.Text.Trim(), out int cid) ||
                !decimal.TryParse(txtRecValue.Text.Trim(), out decimal val))
            {
                MessageBox.Show("Enter valid numeric StudentID, CourseID, and Grade.");
                return;
            }

            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_Secure_EditGrades", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@StudentID", SqlDbType.Int).Value = sid;
                cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = cid;
                cmd.Parameters.Add("@GradeValue", SqlDbType.Decimal).Value = val;

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("Grade encrypted with AES-256 and saved (plaintext nulled).", "Saved", MessageBoxButtons.OK, MessageBoxIcon.Information);
                LoadDecryptedGrades();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "RBAC / MLS Blocked", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void BtnSaveAttendance_Click(object? sender, EventArgs e)
        {
            if (!int.TryParse(txtRecStudentId.Text.Trim(), out int sid) ||
                !int.TryParse(txtRecCourseId.Text.Trim(), out int cid))
            {
                MessageBox.Show("Enter valid numeric StudentID and CourseID.");
                return;
            }

            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_ManageAttendance", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@StudentID", SqlDbType.Int).Value = sid;
                cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = cid;
                cmd.Parameters.Add("@Status", SqlDbType.Bit).Value = chkPresent.Checked;

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("Attendance recorded.", "Saved", MessageBoxButtons.OK, MessageBoxIcon.Information);
                LoadAllAttendance();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "RBAC Blocked", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        // =========================================================================
        // TAB 3: INFERENCE CONTROL (QUERY SET SIZE >= 3)
        // =========================================================================
        private void BuildStatsTab()
        {
            tabStats = new TabPage("Inference Control (Aggregates >= 3)");

            cmbStatType.DropDownStyle = ComboBoxStyle.DropDownList;
            cmbStatType.Items.AddRange(new object[]
            {
                "Avg Grade by Course (CourseID)",
                "Avg Grade by Department (Department Name)",
                "Attendance Rate by Course (CourseID)"
            });
            cmbStatType.SelectedIndex = 0;
            cmbStatType.Location = new Point(15, 16);
            cmbStatType.Size = new Size(280, 24);

            txtStatParam.PlaceholderText = "e.g. 1 or Computer Science";
            txtStatParam.Location = new Point(305, 16);
            txtStatParam.Size = new Size(200, 24);

            btnRunStat.Text = "Execute Aggregate Query";
            btnRunStat.Location = new Point(515, 14);
            btnRunStat.Size = new Size(185, 28);
            btnRunStat.Click += BtnRunStat_Click;

            gridStats.Location = new Point(15, 54);
            gridStats.Size = new Size(1060, 558);
            gridStats.ReadOnly = true;
            gridStats.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;

            tabStats.Controls.AddRange(new Control[] { cmbStatType, txtStatParam, btnRunStat, gridStats });
        }

        private void BtnRunStat_Click(object? sender, EventArgs e)
        {
            string mode = cmbStatType.SelectedItem?.ToString() ?? string.Empty;
            string arg = txtStatParam.Text.Trim();

            try
            {
                using var conn = DbConfig.GetConnection();
                SqlCommand cmd;

                if (mode.StartsWith("Avg Grade by Course"))
                {
                    if (!int.TryParse(arg, out int cid)) { MessageBox.Show("Enter numeric CourseID."); return; }
                    cmd = new SqlCommand("dbo.sp_Stats_AvgGradeByCourse", conn) { CommandType = CommandType.StoredProcedure };
                    cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                    cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = cid;
                }
                else if (mode.StartsWith("Avg Grade by Department"))
                {
                    if (string.IsNullOrWhiteSpace(arg)) { MessageBox.Show("Enter department name."); return; }
                    cmd = new SqlCommand("dbo.sp_Stats_AvgGradeByDepartment", conn) { CommandType = CommandType.StoredProcedure };
                    cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                    cmd.Parameters.Add("@Department", SqlDbType.NVarChar, 50).Value = arg;
                }
                else
                {
                    if (!int.TryParse(arg, out int cid)) { MessageBox.Show("Enter numeric CourseID."); return; }
                    cmd = new SqlCommand("dbo.sp_Stats_AttendanceRateByCourse", conn) { CommandType = CommandType.StoredProcedure };
                    cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                    cmd.Parameters.Add("@CourseID", SqlDbType.Int).Value = cid;
                }

                using (cmd)
                {
                    var dt = new DataTable();
                    using var da = new SqlDataAdapter(cmd);
                    da.Fill(dt);
                    gridStats.DataSource = dt;
                }
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Inference Control / RBAC", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        // =========================================================================
        // TAB 4: ADMIN USER & ROLE MANAGEMENT
        // =========================================================================
        private void BuildAdminUsersTab()
        {
            tabAdminUsers = new TabPage("Admin - Manage Users");

            var lblCreate = new Label { Text = "Create New User (Salted SHA2-512):", Font = new Font("Segoe UI", 9.5f, FontStyle.Bold), Location = new Point(15, 14), Size = new Size(300, 22) };
            txtNewUser.PlaceholderText = "Username";
            txtNewUser.Location = new Point(15, 42);
            txtNewUser.Size = new Size(150, 24);

            txtNewPass.PlaceholderText = "Password";
            txtNewPass.UseSystemPasswordChar = true;
            txtNewPass.Location = new Point(172, 42);
            txtNewPass.Size = new Size(150, 24);

            cmbNewRole.DropDownStyle = ComboBoxStyle.DropDownList;
            cmbNewRole.Items.AddRange(new object[] { "Student", "TA", "Instructor", "Admin", "Guest" });
            cmbNewRole.SelectedIndex = 0;
            cmbNewRole.Location = new Point(330, 42);
            cmbNewRole.Size = new Size(120, 24);

            numNewClearance.Minimum = 0;
            numNewClearance.Maximum = 3;
            numNewClearance.Value = 1;
            numNewClearance.Location = new Point(458, 42);
            numNewClearance.Size = new Size(55, 24);

            btnRegisterUser.Text = "Register User";
            btnRegisterUser.Location = new Point(522, 40);
            btnRegisterUser.Size = new Size(125, 28);
            btnRegisterUser.Click += BtnRegisterUser_Click;

            var lblEdit = new Label { Text = "Assign / Edit Existing Role:", Font = new Font("Segoe UI", 9.5f, FontStyle.Bold), Location = new Point(15, 80), Size = new Size(300, 22) };
            txtEditRoleUser.PlaceholderText = "Target Username";
            txtEditRoleUser.Location = new Point(15, 108);
            txtEditRoleUser.Size = new Size(150, 24);

            cmbEditRole.DropDownStyle = ComboBoxStyle.DropDownList;
            cmbEditRole.Items.AddRange(new object[] { "Student", "TA", "Instructor", "Admin", "Guest" });
            cmbEditRole.SelectedIndex = 0;
            cmbEditRole.Location = new Point(172, 108);
            cmbEditRole.Size = new Size(130, 24);

            numEditClearance.Minimum = 0;
            numEditClearance.Maximum = 3;
            numEditClearance.Value = 1;
            numEditClearance.Location = new Point(310, 108);
            numEditClearance.Size = new Size(55, 24);

            btnUpdateRole.Text = "Update Role";
            btnUpdateRole.Location = new Point(375, 106);
            btnUpdateRole.Size = new Size(125, 28);
            btnUpdateRole.Click += BtnUpdateRole_Click;

            gridUsers.Location = new Point(15, 148);
            gridUsers.Size = new Size(1060, 464);
            gridUsers.ReadOnly = true;
            gridUsers.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;

            tabAdminUsers.Controls.AddRange(new Control[]
            {
                lblCreate, txtNewUser, txtNewPass, cmbNewRole, numNewClearance, btnRegisterUser,
                lblEdit, txtEditRoleUser, cmbEditRole, numEditClearance, btnUpdateRole, gridUsers
            });
        }

        private void LoadAllUsers()
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_Admin_GetAllUsers", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@AdminUsername", SqlDbType.NVarChar, 50).Value = _user.Username;

                var dt = new DataTable();
                using var da = new SqlDataAdapter(cmd);
                da.Fill(dt);
                gridUsers.DataSource = dt;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Admin Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void BtnRegisterUser_Click(object? sender, EventArgs e)
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_RegisterUser", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@AdminUsername", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@NewUsername", SqlDbType.NVarChar, 50).Value = txtNewUser.Text.Trim();
                cmd.Parameters.Add("@PlainPassword", SqlDbType.NVarChar, 100).Value = txtNewPass.Text;
                cmd.Parameters.Add("@NewRole", SqlDbType.NVarChar, 20).Value = cmbNewRole.SelectedItem?.ToString() ?? "Student";
                cmd.Parameters.Add("@NewClearance", SqlDbType.Int).Value = (int)numNewClearance.Value;

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("User registered with salted SHA2-512 hash.", "Success", MessageBoxButtons.OK, MessageBoxIcon.Information);
                txtNewUser.Clear();
                txtNewPass.Clear();
                LoadAllUsers();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Registration Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void BtnUpdateRole_Click(object? sender, EventArgs e)
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_Admin_UpdateUserRole", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@AdminUsername", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@TargetUsername", SqlDbType.NVarChar, 50).Value = txtEditRoleUser.Text.Trim();
                cmd.Parameters.Add("@NewRole", SqlDbType.NVarChar, 20).Value = cmbEditRole.SelectedItem?.ToString() ?? "Student";
                cmd.Parameters.Add("@NewClearance", SqlDbType.Int).Value = (int)numEditClearance.Value;

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("User role and clearance updated.", "Updated", MessageBoxButtons.OK, MessageBoxIcon.Information);
                LoadAllUsers();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Role Update Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        // =========================================================================
        // TAB 5: PART B - REQUEST ROLE UPGRADE
        // =========================================================================
        private void BuildRoleRequestTab()
        {
            tabRoleRequest = new TabPage("Request Role Upgrade");

            var lblRole = new Label { Text = "Requested Role:", Location = new Point(15, 18), Size = new Size(115, 22) };
            cmbRequestedRole.DropDownStyle = ComboBoxStyle.DropDownList;
            cmbRequestedRole.Items.AddRange(new object[] { "Student", "TA", "Instructor" });
            cmbRequestedRole.SelectedIndex = _user.Role switch
            {
                "Guest" => 0,
                "Student" => 1,
                "TA" => 2,
                _ => 1
            };
            cmbRequestedRole.Location = new Point(135, 16);
            cmbRequestedRole.Size = new Size(180, 24);

            var lblReason = new Label { Text = "Reason*:", Location = new Point(15, 52), Size = new Size(115, 22) };
            txtReason.PlaceholderText = "Required justification for role upgrade...";
            txtReason.Location = new Point(135, 50);
            txtReason.Size = new Size(520, 24);

            var lblComments = new Label { Text = "Comments:", Location = new Point(15, 86), Size = new Size(115, 22) };
            txtComments.PlaceholderText = "Optional additional comments...";
            txtComments.Location = new Point(135, 84);
            txtComments.Size = new Size(520, 24);

            btnSubmitRequest.Text = "Submit Role Request";
            btnSubmitRequest.Location = new Point(135, 120);
            btnSubmitRequest.Size = new Size(165, 30);
            btnSubmitRequest.Click += BtnSubmitRequest_Click;

            btnRefreshMyRequests.Text = "Refresh History";
            btnRefreshMyRequests.Location = new Point(310, 120);
            btnRefreshMyRequests.Size = new Size(140, 30);
            btnRefreshMyRequests.Click += (_, _) => LoadMyRoleRequests();

            gridMyRequests.Location = new Point(15, 164);
            gridMyRequests.Size = new Size(1060, 448);
            gridMyRequests.ReadOnly = true;
            gridMyRequests.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;

            tabRoleRequest.Controls.AddRange(new Control[]
            {
                lblRole, cmbRequestedRole, lblReason, txtReason, lblComments,
                txtComments, btnSubmitRequest, btnRefreshMyRequests, gridMyRequests
            });
        }

        private void BtnSubmitRequest_Click(object? sender, EventArgs e)
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_SubmitRoleRequest", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@RequestedRole", SqlDbType.NVarChar, 20).Value = cmbRequestedRole.SelectedItem?.ToString() ?? "TA";
                cmd.Parameters.Add("@Reason", SqlDbType.NVarChar, 500).Value = txtReason.Text;
                cmd.Parameters.Add("@Comments", SqlDbType.NVarChar, 1000).Value =
                    string.IsNullOrWhiteSpace(txtComments.Text) ? DBNull.Value : txtComments.Text;

                var dt = new DataTable();
                using var da = new SqlDataAdapter(cmd);
                da.Fill(dt);
                MessageBox.Show("Role upgrade request submitted with Status = Pending.", "Request Submitted", MessageBoxButtons.OK, MessageBoxIcon.Information);
                txtReason.Clear();
                txtComments.Clear();
                LoadMyRoleRequests();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Role Upgrade Policy", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void LoadMyRoleRequests()
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_GetMyRoleRequests", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = _user.Username;

                var dt = new DataTable();
                using var da = new SqlDataAdapter(cmd);
                da.Fill(dt);
                gridMyRequests.DataSource = dt;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Role Requests Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        // =========================================================================
        // TAB 6: PART B - ADMIN PENDING ROLE REQUESTS
        // =========================================================================
        private void BuildPendingApprovalsTab()
        {
            tabPendingApprovals = new TabPage("Pending Role Requests");

            btnRefreshPending.Text = "Refresh Pending";
            btnRefreshPending.Location = new Point(15, 14);
            btnRefreshPending.Size = new Size(135, 28);
            btnRefreshPending.Click += (_, _) => LoadPendingRequests();

            txtAdminNotes.PlaceholderText = "Optional Admin review notes...";
            txtAdminNotes.Location = new Point(160, 16);
            txtAdminNotes.Size = new Size(360, 24);

            btnApprove.Text = "Approve Request";
            btnApprove.BackColor = Color.FromArgb(30, 130, 76);
            btnApprove.ForeColor = Color.White;
            btnApprove.FlatStyle = FlatStyle.Flat;
            btnApprove.Location = new Point(530, 14);
            btnApprove.Size = new Size(140, 28);
            btnApprove.Click += (_, _) => ReviewRequest("dbo.sp_ApproveRoleRequest");

            btnDeny.Text = "Deny Request";
            btnDeny.BackColor = Color.FromArgb(180, 45, 45);
            btnDeny.ForeColor = Color.White;
            btnDeny.FlatStyle = FlatStyle.Flat;
            btnDeny.Location = new Point(680, 14);
            btnDeny.Size = new Size(130, 28);
            btnDeny.Click += (_, _) => ReviewRequest("dbo.sp_DenyRoleRequest");

            gridPendingRequests.Location = new Point(15, 52);
            gridPendingRequests.Size = new Size(1060, 560);
            gridPendingRequests.ReadOnly = true;
            gridPendingRequests.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
            gridPendingRequests.MultiSelect = false;
            gridPendingRequests.AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill;

            tabPendingApprovals.Controls.AddRange(new Control[]
            {
                btnRefreshPending, txtAdminNotes, btnApprove, btnDeny, gridPendingRequests
            });
        }

        private void LoadPendingRequests()
        {
            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_GetPendingRoleRequests", conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@AdminUsername", SqlDbType.NVarChar, 50).Value = _user.Username;

                var dt = new DataTable();
                using var da = new SqlDataAdapter(cmd);
                da.Fill(dt);
                gridPendingRequests.DataSource = dt;
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Pending Requests Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }

        private void ReviewRequest(string procName)
        {
            if (gridPendingRequests.CurrentRow?.DataBoundItem is not DataRowView drv)
            {
                MessageBox.Show("Select a pending request row first.");
                return;
            }

            int reqId = Convert.ToInt32(drv["RequestID"]);

            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand(procName, conn) { CommandType = CommandType.StoredProcedure };
                cmd.Parameters.Add("@AdminUsername", SqlDbType.NVarChar, 50).Value = _user.Username;
                cmd.Parameters.Add("@RequestID", SqlDbType.Int).Value = reqId;
                cmd.Parameters.Add("@AdminNotes", SqlDbType.NVarChar, 500).Value =
                    string.IsNullOrWhiteSpace(txtAdminNotes.Text) ? DBNull.Value : txtAdminNotes.Text;

                conn.Open();
                cmd.ExecuteNonQuery();
                MessageBox.Show("Role upgrade request processed.", "Success", MessageBoxButtons.OK, MessageBoxIcon.Information);
                txtAdminNotes.Clear();
                LoadPendingRequests();
                LoadAllUsers();
            }
            catch (Exception ex)
            {
                MessageBox.Show(ex.Message, "Review Error", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
        }
    }
}
