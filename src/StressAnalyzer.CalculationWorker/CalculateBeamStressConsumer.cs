using MassTransit;
using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Contracts;
using StressAnalyzer.Domain;
using StressAnalyzer.Infrastructure;

namespace StressAnalyzer.CalculationWorker;

public class CalculateBeamStressConsumer : IConsumer<CalculateBeamStress>
{
    private readonly AppDbContext _db;
    private readonly IStressCalculator _calculator;

    public CalculateBeamStressConsumer(AppDbContext db, IStressCalculator calculator)
    {
        _db = db;
        _calculator = calculator;
    }

    public async Task Consume(ConsumeContext<CalculateBeamStress> context)
    {
        var msg = context.Message;
        var calc = await _db.Calculations
            .FirstOrDefaultAsync(c => c.Id == msg.CalculationId && c.IsLatest);
        if (calc == null) return;

        double stress = _calculator.Calculate(msg.BeamLength, msg.Force,
            msg.MomentOfInertia, msg.DistanceFromNeutralAxis);

        calc.Version += 1;
        calc.ResultStress = stress;
        calc.UpdatedAt = DateTime.UtcNow;
        await _db.SaveChangesAsync();
    }
}
