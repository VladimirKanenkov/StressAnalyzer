namespace StressAnalyzer.Domain;
public interface IStressCalculator
{
    double Calculate(double length, double force, double I, double y);
}
