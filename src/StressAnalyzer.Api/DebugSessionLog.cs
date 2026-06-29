using System.Text.Json;

namespace StressAnalyzer.Api;

internal static class DebugSessionLog
{
    private static readonly string LogPath = Path.GetFullPath(
        Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "debug-a8ad33.log"));

    // #region agent log
    public static void Write(string hypothesisId, string location, string message, object? data = null, string runId = "pre-fix")
    {
        try
        {
            var entry = new
            {
                sessionId = "a8ad33",
                runId,
                hypothesisId,
                location,
                message,
                data,
                timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
            };
            File.AppendAllText(LogPath, JsonSerializer.Serialize(entry) + Environment.NewLine);
        }
        catch
        {
            // ignore debug logging failures
        }
    }
    // #endregion
}
