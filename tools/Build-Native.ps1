# Builds ChapterSelectPlus.mod.dll and the offline tests, and runs the tests, at low priority (the game may be running).
#   tools\Build-Native.ps1 [-Game <ff7rebirth_.exe>, ...]   also runs the code search on those EXE files
# native\build-config.local.json: {"vcvars": ..., "cmake": ..., "ninja": ..., "mod_base": ..., "story_steps": ...}
param([string[]]$Game = @())
$ErrorActionPreference = 'Stop'
(Get-Process -Id $PID).PriorityClass = 'Idle'   # the compiler inherits it
$native = Join-Path (Split-Path $PSScriptRoot -Parent) 'native'
$config = Get-Content (Join-Path $native 'build-config.local.json') -Raw | ConvertFrom-Json
$out = Join-Path (Split-Path $native -Parent) 'build\native'
New-Item -ItemType Directory -Force $out | Out-Null
$bat = Join-Path $out 'build.bat'
Set-Content -LiteralPath $bat -Encoding ascii -Value @"
@echo off
call "$($config.vcvars)" >nul 2>nul
"$($config.cmake)" -S "$native" -B "$out" -G Ninja -DCMAKE_MAKE_PROGRAM="$($config.ninja)" -DCMAKE_BUILD_TYPE=Release -DMOD_BASE="$($config.mod_base)" -DSTORY_STEPS="$($config.story_steps)" || exit /b 1
"$($config.cmake)" --build "$out" -j 4 || exit /b 1
"@
& cmd.exe /c $bat
if ($LASTEXITCODE -ne 0) { throw 'build failed' }
& "$out\parts_test.exe"
if ($LASTEXITCODE -ne 0) { throw 'the parts test failed' }
if ($Game) {
    & "$out\sites_test.exe" @Game
    if ($LASTEXITCODE -ne 0) { throw 'the code search failed' }
}
if (Test-Path "$out\ChapterSelectPlus.mod.dll") { Get-FileHash "$out\ChapterSelectPlus.mod.dll" -Algorithm SHA256 | Format-List Hash, Path }
