namespace SRMS_GUI
{
    public class UserSession
    {
        public string Username { get; set; } = string.Empty;
        public string Role { get; set; } = string.Empty;
        public int ClearanceLevel { get; set; }
        public int? StudentId { get; set; }

        public string ClearanceLabel => ClearanceLevel switch
        {
            0 => "0 - Unclassified (Public)",
            1 => "1 - Confidential",
            2 => "2 - Secret",
            3 => "3 - Top Secret",
            _ => $"Level {ClearanceLevel}"
        };
    }

    public static class SessionContext
    {
        public static UserSession? CurrentUser { get; set; }
    }
}
