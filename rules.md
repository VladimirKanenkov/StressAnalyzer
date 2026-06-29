
## 3. Правила зависимостей между проектами
- `Contracts` не зависит ни от кого.
- `Domain` зависит только от `Contracts` (или не зависит).
- `Infrastructure` зависит от `Domain` и `Contracts`.
- `Api` и `Worker` зависят от `Infrastructure`, `Contracts`, `Domain`.
- Запрещены обратные ссылки (Domain/Contracts не знают об Infrastructure).

## 4. База данных PostgreSQL
- Основная таблица `calculations`:
  - Колонки: `id` (Guid), `beam_length`, `force`, `result_stress` (nullable), `created_at`, `updated_at`, `version` (int), `is_latest` (bool, default true).
  - Первичный ключ: `(id, created_at)`.
  - Партиционирование по диапазону `created_at` (месяц).
- Таблица версионирования `calculation_versions`:
  - Содержит полную историю изменений (`version_id`, `calculation_id`, все поля данных + `archived_at`).
- Триггер `trg_archive_calculation`: перед обновлением записи в `calculations` (если `OLD.is_latest = true`) вставляет строку в `calculation_versions`.
- Вся схема описана в `db/init.sql` и монтируется при старте контейнера PostgreSQL.

## 5. REST API (StressAnalyzer.Api)
- Контроллер `CalculationsController`:
  - `POST /api/calculations` – принимает `CreateCalculationRequest` (`beamLength`, `force`, `momentOfInertia`, `distanceFromNeutralAxis`), создаёт запись в БД (черновик), публикует сообщение `CalculateBeamStress` в RabbitMQ, возвращает `202 Accepted` с `{ CalculationId }`.
  - `GET /api/calculations/{id:guid}` – возвращает последнюю актуальную версию (`is_latest = true`), иначе `404`.
- Конфигурация в `appsettings.json`:
  - `ConnectionStrings:Default` – строка подключения к PostgreSQL.
  - `ConnectionStrings:RabbitMQ` – адрес RabbitMQ.
- MassTransit настраивается в `Program.cs`.

## 6. Фоновый обработчик (StressAnalyzer.CalculationWorker)
- Потребитель `CalculateBeamStressConsumer` реализует `IConsumer<CalculateBeamStress>`.
- Получает сообщение, находит запись в БД по `Id` и `is_latest`.
- Вычисляет напряжение по формуле: `σ = (F * L) * y / I`.
- Обновляет запись: `ResultStress`, `Version += 1`, `UpdatedAt = UtcNow`.
- Триггер БД автоматически архивирует предыдущую версию.

## 7. Доменная логика (StressAnalyzer.Domain)
- Интерфейс `IStressCalculator` с методом `double Calculate(double length, double force, double I, double y)`.
- Реализация `StressCalculator` – чистая функция, без внешних зависимостей.

## 8. Контракты сообщений (StressAnalyzer.Contracts)
- `CalculateBeamStress` – record с полями: `CalculationId` (Guid), `BeamLength` (double), `Force` (double), `MomentOfInertia` (double), `DistanceFromNeutralAxis` (double).

## 9. Тестирование (xUnit + FluentAssertions)
- **Unit-тесты**: покрывают `StressCalculator`, проверяют корректность формулы.
- **Интеграционные тесты**:
  - Используют `WebApplicationFactory<Program>`.
  - Заменяют реальную БД на InMemory.
  - Заменяют MassTransit на `InMemoryTestHarness`.
  - Проверяют сквозной сценарий: POST-запрос -> публикация сообщения -> обработка потребителем.
- **Требования к покрытию**: не менее 70% строк кода (исключая модели, миграции). Использовать Coverlet + ReportGenerator.

## 10. Контейнеризация и развёртывание
- Dockerfile для каждого микросервиса с многоэтапной сборкой (SDK → aspnet:8.0).
- `docker-compose.yml` включает сервисы: `postgres`, `rabbitmq`, `api`, `worker`.
- PostgreSQL инициализируется скриптом `init.sql` из папки `db`.
- Переменные окружения для подключения передаются через блок `environment`.

## 11. CI/CD (Jenkinsfile)
- Декларативный пайплайн со стадиями:
  - Checkout
  - Restore (`dotnet restore`)
  - Build (`dotnet build`)
  - Test (`dotnet test` с параметрами сбора покрытия)
  - Генерация отчёта покрытия (ReportGenerator) и публикация HTML
  - Сборка Docker-образов

## 12. Стиль и правила кода
- **Именование**: PascalCase для типов, методов, свойств; _camelCase для приватных полей.
- Асинхронные методы заканчиваются на `Async`.
- Использовать file-scoped namespaces.
- DTO и контракты – `record`.
- Контроллеры наследуются от `ControllerBase`, помечены `[ApiController]` и `[Route]`.
- Внедрение зависимостей только через конструктор.
- Строки подключения только в конфигурации.
- Логирование – встроенный `ILogger<T>`.
- Комментарии минимальны, код самодокументирован.
- Все пакеты NuGet должны быть явно указаны.

## 13. Запрещённые практики
- Прямые SQL-запросы в коде сервисов.
- Service Locator (кроме стартовых фабрик).
- Бизнес-логика в контроллерах или потребителях.
- Синхронные долгие операции в API.
- Жёстко закодированные строки подключений и пароли.