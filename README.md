# StressAnalyzer

Сервис для расчёта напряжений в балке по заданным параметрам. Запрос приходит через REST API, расчёт выполняется асинхронно в фоновом worker, результат сохраняется в PostgreSQL.

## Как это работает

1. Клиент отправляет параметры балки в API.
2. API сохраняет запись в БД и публикует сообщение в RabbitMQ.
3. Worker получает сообщение, считает напряжение и обновляет записи в БД.
4. Клиент может запросить результат по `calculationId`.

Формула: `σ = (F × L × y) / I`, где `M = F × L`.

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant RabbitMQ
    participant Worker
    participant PostgreSQL

    Client->>API: POST /api/calculations
    API->>PostgreSQL: INSERT calculation
    API->>RabbitMQ: Publish CalculateBeamStress
    API-->>Client: 202 Accepted + calculationId
    RabbitMQ->>Worker: Consume message
    Worker->>PostgreSQL: UPDATE result_stress
    Client->>API: GET /api/calculations/{id}
    API->>PostgreSQL: SELECT
    API-->>Client: 200 OK + result
```

## Стек

| Компонент | Технология |
|-----------|------------|
| API | ASP.NET Core 10, Swagger |
| Worker | .NET Worker Service |
| Сообщения | MassTransit 8 + RabbitMQ |
| БД | PostgreSQL 16, EF Core |
| Тесты | xUnit, FluentAssertions, WebApplicationFactory |

## Структура решения

```
StressAnalyzer/
├── src/
│   ├── StressAnalyzer.Api/              # REST API
│   ├── StressAnalyzer.CalculationWorker/ # Обработчик расчётов
│   ├── StressAnalyzer.Contracts/         # Контракты сообщений (RabbitMQ)
│   ├── StressAnalyzer.Domain/           # Доменная логика (StressCalculator)
│   └── StressAnalyzer.Infrastructure/   # EF Core, модели БД
├── tests/
│   └── StressAnalyzer.Tests/            # Юнит и интеграционные тесты
├── db/
│   └── init.sql                         # DDL: партиции, версионирование
├── docker-compose.yml                   # PostgreSQL, RabbitMQ, API, Worker
├── StressAnalyzer.slnx                  # Solution (.NET 10)
└── StressAnalyzer.slnLaunch             # Профили запуска Visual Studio
```

## Требования

- [.NET SDK 10](https://dotnet.microsoft.com/download)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (для PostgreSQL и RabbitMQ)
- Visual Studio 2026 / VS Code (опционально)

## Быстрый старт (локальная разработка)

### 1. Поднять инфраструктуру

```powershell
docker compose up -d postgres rabbitmq
```

Проверка:

```powershell
docker compose ps
```

### 2. Запустить API и Worker

```powershell
dotnet run --project src/StressAnalyzer.Api
dotnet run --project src/StressAnalyzer.CalculationWorker
```

Или одной командой в двух терминалах / через Visual Studio (см. ниже).

### 3. Открыть Swagger

[http://localhost:5000/swagger](http://localhost:5000/swagger)

### 4. Пример запроса

**Создать расчёт:**

```http
POST http://localhost:5000/api/calculations
Content-Type: application/json

{
  "beamLength": 2.5,
  "force": 1000,
  "momentOfInertia": 0.0001,
  "distanceFromNeutralAxis": 0.05
}
```

Ответ: `202 Accepted` и `calculationId`.

**Получить результат** (после обработки worker):

```http
GET http://localhost:5000/api/calculations/{calculationId}
```

## Запуск в Docker (всё в контейнерах)

```powershell
docker compose up -d --build
```

| Сервис | URL / порт |
|--------|------------|
| API | http://localhost:5000 |
| RabbitMQ Management | http://localhost:15672 (guest/guest) |
| PostgreSQL (с хоста) | `localhost:15432` |

## Отладка в Visual Studio 2026

1. В **Tools → Options → Preview Features** включите **Enable Multi-Project Launch Profiles** (если профили не отображаются).
2. Перезапустите Visual Studio.
3. В списке рядом с **Start** выберите профиль:
   - **Api + Worker** — API и worker вместе
   - **Api only** — только API
4. Запуск: **F5**, остановка: **Shift+F5**.

Перед отладкой поднимите `postgres` и `rabbitmq` через Docker Compose.

При сборке процессы `StressAnalyzer.Api` и `StressAnalyzer.CalculationWorker` автоматически останавливаются (`scripts/stop-hosts.ps1`), чтобы не блокировать DLL.

## Конфигурация

Параметры подключения в `appsettings.json`:

| Ключ | Локальная разработка |
|------|----------------------|
| `ConnectionStrings:Default` | `Host=localhost;Port=15432;...` |
| `ConnectionStrings:RabbitMQ` | `rabbitmq://guest:guest@localhost/` |

**Почему PostgreSQL на порту 15432?** На Windows часто уже установлен локальный PostgreSQL на портах 5432/5433. Docker-контейнер проброшен на **15432**, чтобы не пересекаться с ним.

Учётные данные БД (для локальной разработки):

- База: `stress_analyzer`
- Пользователь: `sa`
- Пароль: `P@ssw0rd`

## База данных

При первом запуске контейнера `postgres` выполняется `db/init.sql`:

- таблица `calculations` с **партиционированием** по `created_at`;
- таблица `calculation_versions` и триггер архивации при обновлении.

Если БД уже создана и нужна партиция для текущего месяца:

```powershell
docker exec stressanalyzer-postgres-1 psql -U sa -d stress_analyzer -c `
  "CREATE TABLE IF NOT EXISTS calculations_2026_06 PARTITION OF calculations FOR VALUES FROM ('2026-06-01') TO ('2026-07-01');"
```

(замените даты на нужный месяц.)

## Тесты

```powershell
dotnet test StressAnalyzer.slnx
```

С покрытием кода:

```powershell
.\run_tests.ps1
```

## Типичные проблемы

| Симптом | Решение |
|---------|---------|
| `MSB3027` — файл DLL заблокирован | Остановите API/Worker (**Shift+F5** в VS) или выполните `.\scripts\stop-hosts.ps1` |
| `28P01` — ошибка входа PostgreSQL | Убедитесь, что API подключается к **15432**, а не к локальному PG на 5432 |
| `no partition of relation "calculations"` | Создайте партицию для текущего месяца (см. раздел «База данных») |
| Docker: `dockerDesktopLinuxEngine` не найден | Запустите Docker Desktop и дождитесь статуса **Running** |
| API не открывается на :5000 | Проверьте, что процесс запущен: `dotnet run --project src/StressAnalyzer.Api` |

## Лицензия

Учебный / внутренний проект. Используйте и изменяйте по согласованию с командой.

## Коммиты

Правила оформления сообщений коммитов: [docs/COMMIT_RULES.md](docs/COMMIT_RULES.md).
