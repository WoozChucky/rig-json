# tests/run.ps1: builds and runs every test program in tests/, on Windows.
#
#   pwsh tests/run.ps1                         with the rig on the PATH
#   pwsh tests/run.ps1 -Rig C:\rig\rig.exe
#
# Each tests\NAME.rig is built into build\tests\NAME.exe, from the
# repository's root, whose rig.lock lets the tests #import "json";, and
# run. A test prints its failures and a last line of counts, and exits with
# status 1 when a check fails or memory isn't freed
# (tests\support\check.rig). The script exits with status 1 when any test
# fails to build or run.
param([string]$Rig = "rig")

# A path is taken from the current directory, before the script moves to
# the root.
if (Test-Path $Rig) { $Rig = (Resolve-Path $Rig).Path }
Set-Location (Join-Path $PSScriptRoot "..")
New-Item -ItemType Directory -Force build\tests | Out-Null

& $Rig version
if ($LASTEXITCODE -ne 0) { Write-Error "run.ps1: can't run '$Rig'; give rig's path with -Rig"; exit 1 }

$failed = 0
$total = 0
foreach ($source in Get-ChildItem tests\*.rig | Sort-Object Name) {
    $name = $source.BaseName
    $total += 1
    & $Rig build "tests\$($source.Name)" -o "build\tests\$name.exe" --quiet
    if ($LASTEXITCODE -ne 0) {
        Write-Output "${name}: doesn't build"
        $failed += 1
        continue
    }
    & ".\build\tests\$name.exe"
    if ($LASTEXITCODE -ne 0) { $failed += 1 }
}

if ($failed -ne 0) {
    Write-Output "$failed of $total test programs failed"
    exit 1
}
Write-Output "all $total test programs passed"
