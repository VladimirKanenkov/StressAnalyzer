#!/usr/bin/env bash
dotnet test StressAnalyzer.slnx --collect:"XPlat Code Coverage" --settings coverlet.runsettings
