<#
.SYNOPSIS
Builds ChapterSelectPlus_P: the steps page's pictures, each step's Story picture in Chapter Select's faded circle.

.DESCRIPTION
1. make_billboards.py has written <Work>\png and <Work>\texture-spec.json (see its docstring).
2. import_billboards.py imports them into FF7R2UProj at /Game/Menu/Billboard/Common/U_Com_Billboard_CSP_<step>
   (BC7, UI group, no mipmaps, as the game's billboards).
3. The editor cooks just those packages into <Work>\cooked.
4. The create-rebirth-mod skill's Pack-EngineIoStore.ps1 packs them into <Work>\pak\ChapterSelectPlus_P.{pak,utoc,ucas}
   (the route proven in the game for engine-cooked textures, 2026-11-26).
Everything runs at Idle priority. No game file enters the repository.
#>
param(
    [Parameter(Mandatory)][string]$Work,
    [string]$Project = 'D:\FF7RebirthModding\FF7R2UProj\End.uproject',
    [string]$Engine = 'D:\FF7RebirthModding\FF7RebirthEngineV4\Engine',
    [string]$PackScript = 'D:\FF7RebirthModding\_shared-master\skills\create-rebirth-mod\scripts\ue\Pack-EngineIoStore.ps1',
    [string]$PakTemplate = 'D:\FF7RebirthModding\Mods\TrainingDummy\Disabled\TrainingDummy_P.pak'
)
$ErrorActionPreference = 'Stop'
[System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'Idle'
$Work = (Resolve-Path -LiteralPath $Work).Path
if ($Work -match ' ') { throw "Work must not contain spaces (the editor runs a script copied there): $Work" }
$specPath = Join-Path $Work 'texture-spec.json'
if (-not (Test-Path $specPath)) { throw "No ${specPath}: run tools\make_billboards.py first" }
$editor = Join-Path $Engine 'Binaries\Win64\UE4Editor-Cmd.exe'
$cooked = Join-Path $Work 'cooked'
if (Test-Path $cooked) { throw "$cooked exists; use a new work folder" }

Copy-Item (Join-Path $PSScriptRoot 'import_billboards.py') (Join-Path $Work 'import_billboards.py') -Force
$env:FF7R_TEXTURE_SPEC = $specPath
$importLog = Join-Path $Work 'import.log'
$p = Start-Process $editor -ArgumentList "`"$Project`" -run=pythonscript -script=`"$Work\import_billboards.py`" -unattended -nopause -nosplash -NoSound -abslog=`"$importLog`"" -WindowStyle Hidden -PassThru
$p.WaitForExit()
$line = Select-String -Path $importLog -Pattern 'FF7R_TEXTURE RESULT=(.*)$' | Select-Object -Last 1
if (-not $line -or -not ($line.Matches[0].Groups[1].Value | ConvertFrom-Json).ok) { throw "import failed; see $importLog" }

$paths = @((Get-Content $specPath -Raw | ConvertFrom-Json).textures | ForEach-Object { $_.gamePath })
$cookLog = Join-Path $Work 'cook.log'
$p = Start-Process $editor -ArgumentList "`"$Project`" -run=cook -targetplatform=WindowsNoEditor -map=$($paths -join '+') -cooksinglepackage -outputdir=`"$cooked`" -unattended -nopause -NoLogTimes -abslog=`"$cookLog`"" -WindowStyle Hidden -PassThru
$p.WaitForExit()
if (-not (Select-String -Path $cookLog -Pattern 'Success - 0 error' -Quiet)) { throw "cook failed; see $cookLog" }

& $PackScript -CookedDir $cooked -Match 'U_Com_Billboard_CSP_' -Name 'ChapterSelectPlus_P' -OutDir (Join-Path $Work 'pak') -Project $Project -Engine $Engine -PakTemplate $PakTemplate
Get-ChildItem (Join-Path $Work 'pak') -File | ForEach-Object { '{0}  {1}  {2}' -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash, $_.Length, $_.Name }
