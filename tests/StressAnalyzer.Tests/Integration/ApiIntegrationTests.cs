using System.Linq;
using System.Net.Http.Json;
using FluentAssertions;
using MassTransit;
using MassTransit.Testing;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using StressAnalyzer.Api;
using StressAnalyzer.Domain;
using StressAnalyzer.Infrastructure;
using Xunit;

namespace StressAnalyzer.Tests.Integration;

public class ApiIntegrationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;
    private readonly ITestHarness _harness;

    public ApiIntegrationTests(WebApplicationFactory<Program> factory)
    {
        // Используем MassTransit test harness и InMemory базу для упрощения
        _factory = factory.WithWebHostBuilder(builder =>
        {
            builder.UseSetting(WebHostDefaults.EnvironmentKey, "Testing");
            builder.UseSetting("DOTNET_ENVIRONMENT", "Testing");
            builder.UseSetting("ASPNETCORE_ENVIRONMENT", "Testing");

            builder.ConfigureServices(services =>
            {
                services.RemoveMassTransitHostedService();

                var massTransitDescriptors = services
                    .Where(d =>
                        (d.ServiceType.FullName?.StartsWith("MassTransit") ?? false) ||
                        (d.ImplementationType?.FullName?.StartsWith("MassTransit") ?? false))
                    .ToList();
                foreach (var descriptor in massTransitDescriptors)
                    services.Remove(descriptor);

                services.AddTransient<IStressCalculator, StressCalculator>();

                services.AddMassTransitTestHarness(cfg =>
                {
                    cfg.AddConsumer<StressAnalyzer.CalculationWorker.CalculateBeamStressConsumer>();
                });
            });
        });

        _harness = _factory.Services.GetTestHarness();
    }

    [Fact]
    public async Task CreateCalculation_ReturnsAccepted_AndPublishesMessage()
    {
        var client = _factory.CreateClient();
        var payload = new
        {
            beamLength = 2.5,
            force = 1000,
            momentOfInertia = 0.0001,
            distanceFromNeutralAxis = 0.05
        };

        var response = await client.PostAsJsonAsync("/api/calculations", payload);

        response.StatusCode.Should().Be(System.Net.HttpStatusCode.Accepted);
        (await _harness.Published.Any<StressAnalyzer.Contracts.CalculateBeamStress>()).Should().BeTrue();
    }
}
