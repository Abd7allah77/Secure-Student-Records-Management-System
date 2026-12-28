using System;
using System.Data;
using System.Drawing;
using System.Windows.Forms;
using Microsoft.Data.SqlClient;

namespace SRMS_GUI
{
    public class LoginForm : Form
    {
        private readonly TextBox txtServer = new();
        private readonly TextBox txtUsername = new();
        private readonly TextBox txtPassword = new();
        private readonly ComboBox cmbQuickDemo = new();
        private readonly Button btnLogin = new();
        private readonly Label lblStatus = new();

        public LoginForm()
        {
            Text = "SRMS - Secure Authentication";
            Size = new Size(460, 340);
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            BackColor = Color.White;

            BuildUi();
        }

        private void BuildUi()
        {
            var lblTitle = new Label
            {
                Text = "Secure Student Records Management System",
                Font = new Font("Segoe UI", 11.5f, FontStyle.Bold),
                ForeColor = Color.FromArgb(24, 54, 96),
                Location = new Point(22, 16),
                Size = new Size(410, 26)
            };

            var lblSub = new Label
            {
                Text = "RBAC  |  MLS (Bell-LaPadula)  |  AES-256  |  Flow & Inference Control",
                Font = new Font("Segoe UI", 8.5f, FontStyle.Regular),
                ForeColor = Color.DimGray,
                Location = new Point(22, 42),
                Size = new Size(410, 20)
            };

            var lblServer = new Label { Text = "SQL Server:", Location = new Point(22, 76), Size = new Size(105, 22) };
            txtServer.Text = "localhost\\SQLEXPRESS";
            txtServer.Location = new Point(135, 74);
            txtServer.Size = new Size(285, 24);

            var lblDemo = new Label { Text = "Quick Fill User:", Location = new Point(22, 110), Size = new Size(105, 22) };
            cmbQuickDemo.DropDownStyle = ComboBoxStyle.DropDownList;
            cmbQuickDemo.Items.AddRange(new object[]
            {
                "-- Select Demo Account --",
                "admin (Clearance 3 - Top Secret)",
                "instructor1 (Clearance 2 - Secret)",
                "ta1 (Clearance 1 - Confidential)",
                "student1 (Clearance 1 - Confidential)",
                "guest1 (Clearance 0 - Unclassified)"
            });
            cmbQuickDemo.SelectedIndex = 0;
            cmbQuickDemo.Location = new Point(135, 108);
            cmbQuickDemo.Size = new Size(285, 24);
            cmbQuickDemo.SelectedIndexChanged += (_, _) =>
            {
                switch (cmbQuickDemo.SelectedIndex)
                {
                    case 1: txtUsername.Text = "admin"; txtPassword.Text = "ChangeThisAdminPassword!"; break;
                    case 2: txtUsername.Text = "instructor1"; txtPassword.Text = "ChangeThisInstructorPassword!"; break;
                    case 3: txtUsername.Text = "ta1"; txtPassword.Text = "ChangeThisTAPassword!"; break;
                    case 4: txtUsername.Text = "student1"; txtPassword.Text = "ChangeThisStudentPassword!"; break;
                    case 5: txtUsername.Text = "guest1"; txtPassword.Text = "ChangeThisGuestPassword!"; break;
                }
            };

            var lblUser = new Label { Text = "Username:", Location = new Point(22, 144), Size = new Size(105, 22) };
            txtUsername.Location = new Point(135, 142);
            txtUsername.Size = new Size(285, 24);

            var lblPass = new Label { Text = "Password:", Location = new Point(22, 178), Size = new Size(105, 22) };
            txtPassword.UseSystemPasswordChar = true;
            txtPassword.Location = new Point(135, 176);
            txtPassword.Size = new Size(285, 24);

            btnLogin.Text = "Secure Sign In";
            btnLogin.BackColor = Color.FromArgb(24, 90, 157);
            btnLogin.ForeColor = Color.White;
            btnLogin.FlatStyle = FlatStyle.Flat;
            btnLogin.Font = new Font("Segoe UI", 9.5f, FontStyle.Bold);
            btnLogin.Location = new Point(135, 214);
            btnLogin.Size = new Size(140, 34);
            btnLogin.Click += BtnLogin_Click;

            lblStatus.ForeColor = Color.Firebrick;
            lblStatus.Location = new Point(22, 256);
            lblStatus.Size = new Size(405, 40);

            Controls.AddRange(new Control[]
            {
                lblTitle, lblSub, lblServer, txtServer, lblDemo, cmbQuickDemo,
                lblUser, txtUsername, lblPass, txtPassword, btnLogin, lblStatus
            });

            AcceptButton = btnLogin;
        }

        private void BtnLogin_Click(object? sender, EventArgs e)
        {
            lblStatus.Text = string.Empty;
            string user = txtUsername.Text.Trim();
            string pass = txtPassword.Text;

            if (string.IsNullOrWhiteSpace(user) || string.IsNullOrEmpty(pass))
            {
                lblStatus.Text = "Enter both username and password.";
                return;
            }

            DbConfig.ConnectionString =
                $"Server={txtServer.Text.Trim()};Database=SecureStudentDB;Trusted_Connection=True;TrustServerCertificate=True;";

            try
            {
                using var conn = DbConfig.GetConnection();
                using var cmd = new SqlCommand("dbo.sp_Login", conn)
                {
                    CommandType = CommandType.StoredProcedure
                };
                cmd.Parameters.Add("@Username", SqlDbType.NVarChar, 50).Value = user;
                cmd.Parameters.Add("@PlainPassword", SqlDbType.NVarChar, 100).Value = pass;

                conn.Open();
                using var reader = cmd.ExecuteReader();
                if (!reader.Read())
                {
                    lblStatus.Text = "Authentication failed: Invalid username or password.";
                    return;
                }

                SessionContext.CurrentUser = new UserSession
                {
                    Username = reader["Username"].ToString() ?? user,
                    Role = reader["Role"].ToString() ?? "Guest",
                    ClearanceLevel = reader["ClearanceLevel"] == DBNull.Value ? 0 : Convert.ToInt32(reader["ClearanceLevel"]),
                    StudentId = reader["StudentID"] == DBNull.Value ? null : Convert.ToInt32(reader["StudentID"])
                };

                Hide();
                using var dashboard = new MainDashboardForm();
                dashboard.ShowDialog();
                txtPassword.Clear();
                Show();
            }
            catch (Exception ex)
            {
                lblStatus.Text = $"Connection/Login error: {ex.Message}";
            }
        }
    }
}
