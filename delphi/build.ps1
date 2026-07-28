# Gostop FMX 앱 빌드 스크립트 (Win64)
# 사용: powershell -ExecutionPolicy Bypass -File build.ps1            (프로덕션 → bin\Gostop.exe)
#       powershell -ExecutionPolicy Bypass -File build.ps1 -Simulator  (재생 빌드 → bin\GostopReplay.exe)
# -Simulator: {$DEFINE SIMULATOR}로 --replay 재생 기능을 포함한 앱을 별도 exe/별도 dcu로 빌드.
#             프로덕션 bin\Gostop.exe 는 건드리지 않는다(assets\help는 프로덕션 빌드분을 공유).
param(
  [switch]$Simulator
)
$ErrorActionPreference = 'Stop'

$Dcc = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\dcc64.exe'
$Cgrc = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\cgrc.exe'
$Lib = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\lib\win64\release'
$Root = $PSScriptRoot                    # delphi\ — 델파이 구현 루트
$Repo = Split-Path $Root -Parent         # 리포 루트 — assets\help 등 언어 공용 자산이 있는 곳

New-Item -ItemType Directory -Force "$Root\bin" | Out-Null

# 1) 매니페스트+아이콘 → .res (PerMonitorV2 High-DPI, 고도리 아이콘)
Set-Location "$Root\src"
& $Cgrc 'Gostop.rc' '-foGostop.res'
if ($LASTEXITCODE -ne 0) { throw 'cgrc 실패' }

$NS = 'System;System.Win;Winapi;System.Types;FMX;Data;Xml'

if ($Simulator) {
  # 2s) 재생 빌드 → bin\GostopReplay.exe (SIMULATOR 정의, dcu는 src\dcu_replay로 격리)
  New-Item -ItemType Directory -Force "$Root\src\dcu_replay" | Out-Null
  $Tmp = "$Root\bin\_repltmp"
  New-Item -ItemType Directory -Force $Tmp | Out-Null
  & $Dcc "-NS$NS" "-U$Lib" "-I$Root\src" "-DSIMULATOR" "-E$Tmp" "-NU$Root\src\dcu_replay" 'Gostop.dpr'
  if ($LASTEXITCODE -ne 0) { throw 'dcc64 실패(-Simulator)' }
  Move-Item -Force "$Tmp\Gostop.exe" "$Root\bin\GostopReplay.exe"
  Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
  Copy-Item "$Root\lib\dll\sqlite3.dll" "$Root\bin\sqlite3.dll" -Force
  Set-Location $Root
  Write-Host ''
  Write-Host '재생 빌드 완료: bin\GostopReplay.exe  (사용: bin\GostopReplay.exe --replay <파일>)' -ForegroundColor Green
  Write-Host '  assets/help는 프로덕션 빌드(build.ps1)의 bin\ 동기화분을 공유합니다.' -ForegroundColor DarkGray
  return
}

New-Item -ItemType Directory -Force "$Root\src\dcu" | Out-Null

# 2) FMX 앱 컴파일 → bin\Gostop.exe (dcu는 src\dcu)
& $Dcc "-NS$NS" "-U$Lib" "-I$Root\src" "-E$Root\bin" "-NU$Root\src\dcu" 'Gostop.dpr'
if ($LASTEXITCODE -ne 0) { throw 'dcc64 실패' }
Set-Location $Root

# 2b) SQLite 런타임 DLL(공식 sqlite.org 배포본)을 exe 옆으로 복사
Copy-Item "$Root\lib\dll\sqlite3.dll" "$Root\bin\sqlite3.dll" -Force

# 3) 실행 리소스 동기화: 런타임에 필요한 것만 복사(아바타 png·효과음 wav). 화투패 이미지는
#    이제 Gostop.rc에 리소스(RCDATA)로 내장되어 exe 안에 있으므로 assets\hwatu는 통째로 제외.
#    svg·ogg·문서(md/tsv)·아바타 이미지 파이프라인 원본(raw 시트·구 소스시트·프롬프트 메모)도 제외
#    (avatars\raw·_source_sheet.png·gemini_prompt.txt는 에셋 재생성용 자료일 뿐 게임이 안 읽음)
robocopy "$Repo\assets" "$Root\bin\assets" /MIR `
  /XD "$Repo\assets\hwatu" "$Repo\assets\avatars\raw" `
  /XF *.ogg *.svg *.md *.tsv gemini_prompt*.txt _source_sheet.png `
  /NJH /NJS /NDL /NFL /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw 'assets 복사(robocopy) 실패' }
$global:LASTEXITCODE = 0

# robocopy /XF·/XD 는 제외 파일/폴더를 삭제하지 않으므로, 기존 배포분에 남은 불필요 파일/폴더 정리
Get-ChildItem -Path "$Root\bin\assets" -Recurse -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Extension -in '.ogg', '.svg', '.md', '.tsv' -or $_.Name -like 'gemini_prompt*.txt' -or $_.Name -eq '_source_sheet.png' } |
  Remove-Item -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path "$Root\bin\assets" -Recurse -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -in 'svg', 'raw' } |
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
if (Test-Path "$Root\bin\assets\hwatu") { Remove-Item -Recurse -Force "$Root\bin\assets\hwatu" }

# 4) 도움말 문서(사용설명서·고스톱룰 HTML) 동기화 — 타이틀 화면 버튼이 exe 기준 help\로 연다
robocopy "$Repo\help" "$Root\bin\help" /MIR /NJH /NJS /NDL /NFL /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw 'help 복사(robocopy) 실패' }
$global:LASTEXITCODE = 0

Write-Host ''
Write-Host '빌드 완료: bin\Gostop.exe (+ bin\assets, bin\help 동기화)' -ForegroundColor Green
