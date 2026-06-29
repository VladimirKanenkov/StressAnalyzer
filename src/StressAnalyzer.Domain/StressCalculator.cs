namespace StressAnalyzer.Domain;
public class StressCalculator : IStressCalculator
{
    public double Calculate(double length, double force, double I, double y)
    {
        double moment = force * length;
        return (moment * y) / I;
    }
}
