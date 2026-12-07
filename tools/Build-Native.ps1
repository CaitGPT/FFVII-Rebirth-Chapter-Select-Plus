param(
    [Parameter(Mandatory)][string]$BuildDirectory,
    # Machine paths: a JSON file with CMake, Ue4ssSource, UEPseudoSource, ImguiSource, ImguiTextEditSource and
    # Ue4ssImportLib (native/build-config.example.json; Simulator Stages' and Junon Colosseum's configs work as they are).
    [Parameter(Mandatory)][string]$ConfigPath,
    # Build and run only the offline tests (no UE4SS needed beyond CMake and MSVC).
    [switch]$TestsOnly,
    # With -TestsOnly: game exes (ff7rebirth_.exe, any build) to run the helper's code search on, read from disk.
    [string[]]$GameExe = @()
)
# Builds the native helper (Release\main.dll) from native/, at BelowNormal priority (the game may be running).
# Install it as End\Binaries\Win64\ue4ss\Mods\ChapterSelectPlus\dlls\main.dll. It is tied to UE4SS 3.0.1.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch {}   # cmake, MSBuild and cl inherit it
$config = @{}
(Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $config[$_.Name] = $_.Value }
function Setting([string]$key) {
    if ($config[$key]) { return [string]$config[$key] }
    throw "$key is missing from $ConfigPath"
}
$cmakeExe = Setting 'CMake'
if ($TestsOnly) {
    & $cmakeExe -S (Join-Path $root 'native') -B $BuildDirectory -G 'Visual Studio 17 2022' -A x64 -DCSP_LOGIC_TESTS_ONLY=ON
    if ($LASTEXITCODE -ne 0) { throw 'Configure failed' }
    & $cmakeExe --build $BuildDirectory --config Release
    if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }
    & (Join-Path $BuildDirectory 'Release\logic_test.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Logic tests failed' }
    if ($GameExe.Count) {
        & (Join-Path $BuildDirectory 'Release\sites_test.exe') @GameExe
        if ($LASTEXITCODE -ne 0) { throw 'Code search failed on at least one exe' }
    }
    return
}
& $cmakeExe -S (Join-Path $root 'native') -B $BuildDirectory -G 'Visual Studio 17 2022' -A x64 `
    "-DUE4SS_SOURCE=$(Setting 'Ue4ssSource')" `
    "-DUEPSEUDO_SOURCE=$(Setting 'UEPseudoSource')" `
    "-DIMGUI_SOURCE=$(Setting 'ImguiSource')" `
    "-DIMGUI_TEXT_EDIT_SOURCE=$(Setting 'ImguiTextEditSource')" `
    "-DUE4SS_IMPORT_LIB=$(Setting 'Ue4ssImportLib')"
if ($LASTEXITCODE -ne 0) { throw 'Configure failed' }
& $cmakeExe --build $BuildDirectory --config Release
if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }
Get-FileHash -LiteralPath (Join-Path $BuildDirectory 'Release\main.dll') -Algorithm SHA256
