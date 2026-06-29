namespace StressAnalyzer.Contracts;
public record CalculateBeamStress
{
    public Guid CalculationId { get; init; }
    public double BeamLength { get; init; }
    public double Force { get; init; }
    public double MomentOfInertia { get; init; }
    public double DistanceFromNeutralAxis { get; init; }
}
