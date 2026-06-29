$processNames = @('StressAnalyzer.Api', 'StressAnalyzer.CalculationWorker')
foreach ($name in $processNames) {
    Get-Process -Name $name -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
