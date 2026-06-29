namespace StressAnalyzer.Infrastructure.Models;

public class Calculation
{
    public Guid Id { get; set; }
    public double BeamLength { get; set; }
    public double Force { get; set; }
    public double? ResultStress { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public int Version { get; set; } = 1;
    public bool IsLatest { get; set; } = true;
}
