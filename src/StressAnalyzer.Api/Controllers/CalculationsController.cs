using MassTransit;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Contracts;
using StressAnalyzer.Infrastructure;
using StressAnalyzer.Infrastructure.Models;

namespace StressAnalyzer.Api.Controllers;

[ApiController]
[Route("api/[controller]")]
public class CalculationsController : ControllerBase
{
    private readonly IPublishEndpoint _publishEndpoint;
    private readonly AppDbContext _db;

    public CalculationsController(IPublishEndpoint publishEndpoint, AppDbContext db)
    {
        _publishEndpoint = publishEndpoint;
        _db = db;
    }

    [HttpPost]
    public async Task<IActionResult> Create([FromBody] CreateCalculationRequest request)
    {
        var id = Guid.NewGuid();
        var command = new CalculateBeamStress
        {
            CalculationId = id,
            BeamLength = request.BeamLength,
            Force = request.Force,
            MomentOfInertia = request.MomentOfInertia,
            DistanceFromNeutralAxis = request.DistanceFromNeutralAxis
        };

        var calc = new Calculation
        {
            Id = id,
            BeamLength = request.BeamLength,
            Force = request.Force,
            CreatedAt = DateTime.UtcNow
        };
        _db.Calculations.Add(calc);
        await _db.SaveChangesAsync();

        await _publishEndpoint.Publish(command);

        return Accepted(new { CalculationId = id });
    }

    [HttpGet("{id:guid}")]
    public async Task<IActionResult> Get(Guid id)
    {
        var calc = await _db.Calculations
            .Where(c => c.Id == id && c.IsLatest)
            .FirstOrDefaultAsync();
        if (calc == null) return NotFound();
        return Ok(calc);
    }
}

public record CreateCalculationRequest(
    double BeamLength,
    double Force,
    double MomentOfInertia,
    double DistanceFromNeutralAxis
);
