# 고스톱 시뮬레이터(콘솔) 빌드 스크립트 — SIMULATOR 정의, {$APPTYPE CONSOLE}
# 사용: powershell -ExecutionPolicy Bypass -File build-sim.ps1
$ErrorActionPreference = 'Stop'

$Dcc = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe'
$Lib = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\lib\win64\release'
$Root = $PSScriptRoot

New-Item -ItemType Directory -Force "$Root\bin" | Out-Null
New-Item -ItemType Directory -Force "$Root\src\dcu_sim" | Out-Null

$NS = 'System;System.Win;Winapi;System.Types;Data;Xml'
Set-Location "$Root\src\bench"
& $Dcc "-NS$NS" "-U$Lib;$Root\src\engine" "-DSIMULATOR" "-E$Root\bin" "-NU$Root\src\dcu_sim" 'GostopSim.dpr'
if ($LASTEXITCODE -ne 0) { throw 'dcc64 실패' }
Set-Location $Root

Write-Host ''
Write-Host '시뮬레이터 빌드 완료: bin\GostopSim.exe' -ForegroundColor Green
