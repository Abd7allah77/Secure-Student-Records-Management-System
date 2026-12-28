using Microsoft.Data.SqlClient;

namespace SRMS_GUI
{
    public static class DbConfig
    {
        public static string ConnectionString { get; set; } =
            "Server=localhost\\SQLEXPRESS;Database=SecureStudentDB;Trusted_Connection=True;TrustServerCertificate=True;";

        public static SqlConnection GetConnection()
        {
            return new SqlConnection(ConnectionString);
        }
    }
}
