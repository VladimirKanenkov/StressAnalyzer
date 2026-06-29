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
