# HIDKeyboard 빌드 스크립트
#
#   .\build.ps1              전체 리빌드
#   .\build.ps1 -Run         빌드 후 실행
#
# 산출물:  bin\HIDKeyboard.exe   (DCU 는 dcu\ 로 분리)

param(
  [switch]$Run   # 빌드 성공 시 앱을 실행한다
)

$ErrorActionPreference = 'Stop'

$Root    = $PSScriptRoot
$SrcDir  = Join-Path $Root 'src'
$BinDir  = Join-Path $Root 'bin'
$DcuDir  = Join-Path $Root 'dcu'

$Studio  = 'C:\Program Files (x86)\Embarcadero\Studio\37.0\bin'
$Brcc32  = Join-Path $Studio 'brcc32.exe'
$Dcc64   = Join-Path $Studio 'dcc64.exe'

# 공용 컴포넌트(SCLog 등) 검색 경로
$UnitPath = 'C:\works\COMPONENT\core\src'

foreach ($exe in $Brcc32, $Dcc64) {
  if (-not (Test-Path $exe)) {
    throw "컴파일러를 찾을 수 없습니다: $exe"
  }
}

# 실행 중이면 링크가 실패하므로 먼저 종료한다
$running = Get-Process -Name HIDKeyboard -ErrorAction SilentlyContinue
if ($running) {
  Write-Host "실행 중인 HIDKeyboard.exe 를 종료합니다 (PID $($running.Id -join ', '))"
  $running | Stop-Process -Force
  Start-Sleep -Milliseconds 400
}

foreach ($dir in $BinDir, $DcuDir) {
  if (-not (Test-Path $dir)) {
    New-Item -ItemType Directory -Path $dir | Out-Null
  }
}

Push-Location $SrcDir
try {
  # 1) 리소스 — 매니페스트(PerMonitorV2 DPI)를 RT_MANIFEST 로 묶는다
  Write-Host "`n[1/2] 리소스 컴파일" -ForegroundColor Cyan
  & $Brcc32 'HIDKeyboard.rc'
  if ($LASTEXITCODE -ne 0) { throw "brcc32 실패 (exit $LASTEXITCODE)" }

  # 2) 컴파일 — -NU 로 DCU 를 dcu\ 에 분리, -E 로 exe 를 bin\ 에
  Write-Host "`n[2/2] 컴파일" -ForegroundColor Cyan
  & $Dcc64 -B `
      -U"$UnitPath" `
      "-NSSystem;Winapi;Vcl;Data" `
      -NU"$DcuDir" `
      -E"$BinDir" `
      'HIDKeyboard.dpr'
  if ($LASTEXITCODE -ne 0) { throw "dcc64 실패 (exit $LASTEXITCODE)" }
}
finally {
  Pop-Location
}

$exePath = Join-Path $BinDir 'HIDKeyboard.exe'
$info = Get-Item $exePath
Write-Host "`n빌드 성공: $exePath  ($([math]::Round($info.Length / 1MB, 2)) MB)" -ForegroundColor Green

if ($Run) {
  Write-Host "실행합니다..."
  Start-Process -FilePath $exePath
}
