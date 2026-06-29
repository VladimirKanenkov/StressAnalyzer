using StressAnalyzer.Domain;
using Xunit;

namespace StressAnalyzer.Tests.Unit;

public class StressCalculatorTests
{
    [Fact]
    public void Calculate_ReturnsExpectedStress()
    {
        var calc = new StressCalculator();
        double stress = calc.Calculate(length: 2.0, force: 500, I: 0.0001, y: 0.05);
        // M = 1000, stress = (1000 * 0.05) / 0.0001 = 500000
        Assert.Equal(500000, stress, 5);
    }
}
