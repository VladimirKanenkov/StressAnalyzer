using MassTransit;
using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Api;
using StressAnalyzer.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// PostgreSQL
if (builder.Environment.IsEnvironment("Testing"))
{
    builder.Services.AddDbContext<AppDbContext>(options =>
        options.UseInMemoryDatabase("TestDb"));
}
else
{
    builder.Services.AddDbContext<AppDbContext>(options =>
        options.UseNpgsql(builder.Configuration.GetConnectionString("Default")));
}

// MassTransit + RabbitMQ
DebugSessionLog.Write("C", "Program.cs:massTransit", "Configuring MassTransit RabbitMQ",
    new { rabbitMq = builder.Configuration.GetConnectionString("RabbitMQ"), environment = builder.Environment.EnvironmentName });

builder.Services.AddMassTransit(x =>
{
    x.UsingRabbitMq((ctx, cfg) =>
    {
        cfg.Host(builder.Configuration.GetConnectionString("RabbitMQ"));
        cfg.ConfigureEndpoints(ctx);
    });
});

var app = builder.Build();

app.Lifetime.ApplicationStarted.Register(() =>
{
    var urls = app.Urls.Any() ? string.Join(",", app.Urls) : builder.Configuration["ASPNETCORE_URLS"] ?? "unknown";
    DebugSessionLog.Write("B", "Program.cs:started", "API application started", new { urls, port5000Listening = urls.Contains("5000") });
});

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.MapControllers();
app.Run();

// Для интеграционных тестов (чтобы WebApplicationFactory видел Program)
public partial class Program { }
