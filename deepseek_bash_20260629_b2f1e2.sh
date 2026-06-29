#!/usr/bin/env bash
set -e

# Имя решения
SOLUTION_NAME="StressAnalyzer"
# Корневая папка
mkdir $SOLUTION_NAME
cd $SOLUTION_NAME

# === 1. СОЗДАНИЕ РЕШЕНИЯ И ПРОЕКТОВ ===
dotnet new sln -n $SOLUTION_NAME

# Проекты
dotnet new webapi -n StressAnalyzer.Api -o src/StressAnalyzer.Api --no-https
dotnet new classlib -n StressAnalyzer.Contracts -o src/StressAnalyzer.Contracts
dotnet new classlib -n StressAnalyzer.Domain -o src/StressAnalyzer.Domain
dotnet new classlib -n StressAnalyzer.Infrastructure -o src/StressAnalyzer.Infrastructure
dotnet new worker -n StressAnalyzer.CalculationWorker -o src/StressAnalyzer.CalculationWorker
dotnet new xunit -n StressAnalyzer.Tests -o tests/StressAnalyzer.Tests

# Добавляем проекты в решение
dotnet sln add src/StressAnalyzer.Api/StressAnalyzer.Api.csproj
dotnet sln add src/StressAnalyzer.Contracts/StressAnalyzer.Contracts.csproj
dotnet sln add src/StressAnalyzer.Domain/StressAnalyzer.Domain.csproj
dotnet sln add src/StressAnalyzer.Infrastructure/StressAnalyzer.Infrastructure.csproj
dotnet sln add src/StressAnalyzer.CalculationWorker/StressAnalyzer.CalculationWorker.csproj
dotnet sln add tests/StressAnalyzer.Tests/StressAnalyzer.Tests.csproj

# === 2. ДОБАВЛЕНИЕ ПАКЕТОВ ===
# API
dotnet add src/StressAnalyzer.Api package MassTransit.RabbitMQ
dotnet add src/StressAnalyzer.Api package Npgsql.EntityFrameworkCore.PostgreSQL

# Worker
dotnet add src/StressAnalyzer.CalculationWorker package MassTransit.RabbitMQ
dotnet add src/StressAnalyzer.CalculationWorker package Microsoft.Extensions.Hosting

# Infrastructure
dotnet add src/StressAnalyzer.Infrastructure package Npgsql.EntityFrameworkCore.PostgreSQL
dotnet add src/StressAnalyzer.Infrastructure package Microsoft.EntityFrameworkCore.Design

# Тесты
dotnet add tests/StressAnalyzer.Tests package Microsoft.AspNetCore.Mvc.Testing
dotnet add tests/StressAnalyzer.Tests package MassTransit.Testing
dotnet add tests/StressAnalyzer.Tests package Testcontainers.PostgreSql
dotnet add tests/StressAnalyzer.Tests package Testcontainers.RabbitMq
dotnet add tests/StressAnalyzer.Tests package FluentAssertions
dotnet add tests/StressAnalyzer.Tests package Respawn

# === 3. НАСТРОЙКА ССЫЛОК МЕЖДУ ПРОЕКТАМИ ===
dotnet add src/StressAnalyzer.Api reference src/StressAnalyzer.Contracts
dotnet add src/StressAnalyzer.Api reference src/StressAnalyzer.Infrastructure

dotnet add src/StressAnalyzer.CalculationWorker reference src/StressAnalyzer.Contracts
dotnet add src/StressAnalyzer.CalculationWorker reference src/StressAnalyzer.Infrastructure
dotnet add src/StressAnalyzer.CalculationWorker reference src/StressAnalyzer.Domain

dotnet add tests/StressAnalyzer.Tests reference src/StressAnalyzer.Api
dotnet add tests/StressAnalyzer.Tests reference src/StressAnalyzer.CalculationWorker

# === 4. УДАЛЕНИЕ ЛИШНИХ ФАЙЛОВ (шаблонных) ===
rm -f src/StressAnalyzer.Api/WeatherForecast.cs
rm -f src/StressAnalyzer.Api/Controllers/WeatherForecastController.cs
rm -f src/StressAnalyzer.Infrastructure/Class1.cs
rm -f src/StressAnalyzer.Domain/Class1.cs
rm -f src/StressAnalyzer.Contracts/Class1.cs
rm -f src/StressAnalyzer.CalculationWorker/Worker.cs
rm -f tests/StressAnalyzer.Tests/UnitTest1.cs

mkdir -p src/StressAnalyzer.Api/Controllers
mkdir -p src/StressAnalyzer.Infrastructure/Models
mkdir -p db

# === 5. НАПОЛНЕНИЕ ФАЙЛОВ КОДОМ ===

# 5.1 Контракты
cat > src/StressAnalyzer.Contracts/CalculateBeamStress.cs <<'EOF'
namespace StressAnalyzer.Contracts;
public record CalculateBeamStress
{
    public Guid CalculationId { get; init; }
    public double BeamLength { get; init; }
    public double Force { get; init; }
    public double MomentOfInertia { get; init; }
    public double DistanceFromNeutralAxis { get; init; }
}
EOF

# 5.2 Домен
cat > src/StressAnalyzer.Domain/IStressCalculator.cs <<'EOF'
namespace StressAnalyzer.Domain;
public interface IStressCalculator
{
    double Calculate(double length, double force, double I, double y);
}
EOF

cat > src/StressAnalyzer.Domain/StressCalculator.cs <<'EOF'
namespace StressAnalyzer.Domain;
public class StressCalculator : IStressCalculator
{
    public double Calculate(double length, double force, double I, double y)
    {
        double moment = force * length;
        return (moment * y) / I;
    }
}
EOF

# 5.3 Infrastructure (DbContext + модель)
cat > src/StressAnalyzer.Infrastructure/AppDbContext.cs <<'EOF'
using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Infrastructure.Models;

namespace StressAnalyzer.Infrastructure;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) {}
    public DbSet<Calculation> Calculations => Set<Calculation>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Calculation>(entity =>
        {
            entity.HasKey(e => new { e.Id, e.CreatedAt });
            entity.Property(e => e.BeamLength).IsRequired();
            entity.Property(e => e.Force).IsRequired();
            entity.Property(e => e.ResultStress).IsRequired(false);
            entity.Property(e => e.IsLatest).HasDefaultValue(true);
        });
    }
}
EOF

cat > src/StressAnalyzer.Infrastructure/Models/Calculation.cs <<'EOF'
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
EOF

# 5.4 API (Program.cs + контроллер + appsettings)
cat > src/StressAnalyzer.Api/Program.cs <<'EOF'
using MassTransit;
using Microsoft.EntityFrameworkCore;
using StressAnalyzer.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// PostgreSQL
builder.Services.AddDbContext<AppDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("Default")));

// MassTransit + RabbitMQ
builder.Services.AddMassTransit(x =>
{
    x.UsingRabbitMq((ctx, cfg) =>
    {
        cfg.Host(builder.Configuration.GetConnectionString("RabbitMQ"));
        cfg.ConfigureEndpoints(ctx);
    });
});

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.MapControllers();
app.Run();

// Для интеграционных тестов (чтобы WebApplicationFactory видел Program)
public partial class Program { }
EOF

cat > src/StressAnalyzer.Api/Controllers/CalculationsController.cs <<'EOF'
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
EOF

cat > src/StressAnalyzer.Api/appsettings.json <<'EOF'
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.AspNetCore": "Warning"
    }
  },
  "AllowedHosts": "*",
  "ConnectionStrings": {
    "Default": "Host=localhost;Database=stress_analyzer;Username=sa;Password=P@ssw0rd",
    "RabbitMQ": "rabbitmq://guest:guest@localhost/"
  }
}
EOF

# 5.5 Worker
cat > src/StressAnalyzer.CalculationWorker/Program.cs <<'EOF'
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
EOF

cat > src/StressAnalyzer.CalculationWorker/CalculateBeamStressConsumer.cs <<'EOF'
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
EOF

cat > src/StressAnalyzer.CalculationWorker/appsettings.json <<'EOF'
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.Hosting.Lifetime": "Information"
    }
  },
  "ConnectionStrings": {
    "Default": "Host=localhost;Database=stress_analyzer;Username=sa;Password=P@ssw0rd",
    "RabbitMQ": "rabbitmq://guest:guest@localhost/"
  }
}
EOF

# 5.6 Dockerfiles и docker-compose
cat > src/StressAnalyzer.Api/Dockerfile <<'EOF'
FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS base
WORKDIR /app
EXPOSE 80

FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY ["src/StressAnalyzer.Api/StressAnalyzer.Api.csproj", "StressAnalyzer.Api/"]
COPY ["src/StressAnalyzer.Contracts/StressAnalyzer.Contracts.csproj", "StressAnalyzer.Contracts/"]
COPY ["src/StressAnalyzer.Infrastructure/StressAnalyzer.Infrastructure.csproj", "StressAnalyzer.Infrastructure/"]
COPY ["src/StressAnalyzer.Domain/StressAnalyzer.Domain.csproj", "StressAnalyzer.Domain/"]
RUN dotnet restore "StressAnalyzer.Api/StressAnalyzer.Api.csproj"
COPY src/ .
WORKDIR "/src/StressAnalyzer.Api"
RUN dotnet build -c Release -o /app/build

FROM build AS publish
RUN dotnet publish -c Release -o /app/publish /p:UseAppHost=false

FROM base AS final
WORKDIR /app
COPY --from=publish /app/publish .
ENTRYPOINT ["dotnet", "StressAnalyzer.Api.dll"]
EOF

cat > src/StressAnalyzer.CalculationWorker/Dockerfile <<'EOF'
FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS base
WORKDIR /app

FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY ["src/StressAnalyzer.CalculationWorker/StressAnalyzer.CalculationWorker.csproj", "StressAnalyzer.CalculationWorker/"]
COPY ["src/StressAnalyzer.Contracts/StressAnalyzer.Contracts.csproj", "StressAnalyzer.Contracts/"]
COPY ["src/StressAnalyzer.Infrastructure/StressAnalyzer.Infrastructure.csproj", "StressAnalyzer.Infrastructure/"]
COPY ["src/StressAnalyzer.Domain/StressAnalyzer.Domain.csproj", "StressAnalyzer.Domain/"]
RUN dotnet restore "StressAnalyzer.CalculationWorker/StressAnalyzer.CalculationWorker.csproj"
COPY src/ .
WORKDIR "/src/StressAnalyzer.CalculationWorker"
RUN dotnet build -c Release -o /app/build

FROM build AS publish
RUN dotnet publish -c Release -o /app/publish /p:UseAppHost=false

FROM base AS final
WORKDIR /app
COPY --from=publish /app/publish .
ENTRYPOINT ["dotnet", "StressAnalyzer.CalculationWorker.dll"]
EOF

cat > docker-compose.yml <<'EOF'
version: '3.8'

services:
  postgres:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: stress_analyzer
      POSTGRES_USER: sa
      POSTGRES_PASSWORD: P@ssw0rd
    volumes:
      - pgdata:/var/lib/postgresql/data
      - ./db/init.sql:/docker-entrypoint-initdb.d/init.sql
    ports:
      - "5432:5432"

  rabbitmq:
    image: rabbitmq:3-management-alpine
    ports:
      - "5672:5672"
      - "15672:15672"

  api:
    build:
      context: .
      dockerfile: src/StressAnalyzer.Api/Dockerfile
    environment:
      ConnectionStrings__Default: "Host=postgres;Database=stress_analyzer;Username=sa;Password=P@ssw0rd"
      ConnectionStrings__RabbitMQ: "rabbitmq://guest:guest@rabbitmq/"
    depends_on:
      - postgres
      - rabbitmq
    ports:
      - "5000:80"

  worker:
    build:
      context: .
      dockerfile: src/StressAnalyzer.CalculationWorker/Dockerfile
    environment:
      ConnectionStrings__Default: "Host=postgres;Database=stress_analyzer;Username=sa;Password=P@ssw0rd"
      ConnectionStrings__RabbitMQ: "rabbitmq://guest:guest@rabbitmq/"
    depends_on:
      - postgres
      - rabbitmq

volumes:
  pgdata:
EOF

# 5.7 Скрипт инициализации БД (партиционирование + версионирование)
cat > db/init.sql <<'EOF'
CREATE TABLE calculations (
    id              UUID NOT NULL,
    beam_length     DOUBLE PRECISION NOT NULL,
    force           DOUBLE PRECISION NOT NULL,
    result_stress   DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    version         INT NOT NULL DEFAULT 1,
    is_latest       BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

CREATE TABLE calculations_2026_07 PARTITION OF calculations
    FOR VALUES FROM ('2026-07-01') TO ('2026-08-01');
CREATE TABLE calculations_2026_08 PARTITION OF calculations
    FOR VALUES FROM ('2026-08-01') TO ('2026-09-01');
CREATE TABLE calculations_2026_09 PARTITION OF calculations
    FOR VALUES FROM ('2026-09-01') TO ('2026-10-01');

CREATE TABLE calculation_versions (
    version_id      BIGSERIAL PRIMARY KEY,
    calculation_id  UUID NOT NULL,
    beam_length     DOUBLE PRECISION NOT NULL,
    force           DOUBLE PRECISION NOT NULL,
    result_stress   DOUBLE PRECISION,
    created_at      TIMESTAMPTZ NOT NULL,
    updated_at      TIMESTAMPTZ NOT NULL,
    version         INT NOT NULL,
    archived_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION archive_calculation_version()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.is_latest THEN
        INSERT INTO calculation_versions (
            calculation_id, beam_length, force, result_stress,
            created_at, updated_at, version, archived_at
        ) VALUES (
            OLD.id, OLD.beam_length, OLD.force, OLD.result_stress,
            OLD.created_at, OLD.updated_at, OLD.version, now()
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_archive_calculation
    BEFORE UPDATE ON calculations
    FOR EACH ROW
    EXECUTE FUNCTION archive_calculation_version();
EOF

# 5.8 Базовый интеграционный тест (заглушка, остальные допишете)
cat > tests/StressAnalyzer.Tests/Integration/ApiIntegrationTests.cs <<'EOF'
using System.Net.Http.Json;
using FluentAssertions;
using MassTransit.Testing;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using StressAnalyzer.Api;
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
            builder.ConfigureServices(services =>
            {
                services.RemoveAll<DbContextOptions<AppDbContext>>();
                services.AddDbContext<AppDbContext>(opts =>
                    opts.UseInMemoryDatabase("TestDb"));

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
EOF

# Юнит-тест доменной логики
mkdir -p tests/StressAnalyzer.Tests/Unit
cat > tests/StressAnalyzer.Tests/Unit/StressCalculatorTests.cs <<'EOF'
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
EOF

# === 6. ВСПОМОГАТЕЛЬНЫЙ СКРИПТ ДЛЯ ЗАПУСКА ТЕСТОВ ===
cat > run_tests.sh <<'EOF'
#!/usr/bin/env bash
dotnet test StressAnalyzer.sln --collect:"XPlat Code Coverage" --settings coverlet.runsettings
EOF
chmod +x run_tests.sh

# coverlet.runsettings для сбора покрытия
cat > coverlet.runsettings <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<RunSettings>
  <DataCollectionRunSettings>
    <DataCollectors>
      <DataCollector friendlyName="XPlat Code Coverage">
        <Configuration>
          <Format>cobertura</Format>
        </Configuration>
      </DataCollector>
    </DataCollectors>
  </DataCollectionRunSettings>
</RunSettings>
EOF

echo "============================================="
echo "Проект $SOLUTION_NAME успешно создан."
echo "Структура:"
echo "  src/StressAnalyzer.Api               - REST API"
echo "  src/StressAnalyzer.CalculationWorker - фоновый обработчик расчётов"
echo "  src/StressAnalyzer.Contracts         - контракты RabbitMQ"
echo "  src/StressAnalyzer.Domain            - доменная логика"
echo "  src/StressAnalyzer.Infrastructure    - контекст БД, модели"
echo "  tests/StressAnalyzer.Tests           - юнит/интеграционные тесты"
echo "  db/init.sql                          - DDL с партициями и версионированием"
echo "  docker-compose.yml                   - окружение"
echo ""
echo "Дальнейшие шаги:"
echo "  1. Проверьте настройки подключения в appsettings.json / docker-compose."
echo "  2. Для миграций БД можно использовать dotnet ef (предварительно настроить)."
echo "  3. Запустите интеграционные тесты: ./run_tests.sh"
echo "  4. Поднимите инфраструктуру: docker compose up -d postgres rabbitmq"
echo "  5. Запустите API и Worker локально или в контейнерах."
echo "============================================="