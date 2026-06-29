using MassTransit;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using StressAnalyzer.CalculationWorker;
using StressAnalyzer.Domain;
using StressAnalyzer.Infrastructure;

var host = Host.CreateDefaultBuilder(args)
    .ConfigureServices((ctx, services) =>
    {
        services.AddDbContext<AppDbContext>(options =>
            options.UseNpgsql(ctx.Configuration.GetConnectionString("Default")));
        services.AddTransient<IStressCalculator, StressCalculator>();
        services.AddMassTransit(x =>
        {
            x.AddConsumer<CalculateBeamStressConsumer>();
            x.UsingRabbitMq((context, cfg) =>
            {
                cfg.Host(ctx.Configuration.GetConnectionString("RabbitMQ"));
                cfg.ReceiveEndpoint("calculate-beam-stress", e =>
                {
                    e.ConfigureConsumer<CalculateBeamStressConsumer>(context);
                });
            });
        });
    })
    .Build();

await host.RunAsync();
