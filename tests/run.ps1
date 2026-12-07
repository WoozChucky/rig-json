# tests/run.ps1: runs the module's unit tests, then builds and runs every
# test program in tests/, on Windows.
#
#   pwsh tests/run.ps1                         with the rig on the PATH
#   pwsh tests/run.ps1 -Rig C:\rig\rig.exe
#
# It first runs rig fetch, which puts the libraries rig.lock names (utf8)
# in the cache, going to the network only for one the cache hasn't got.
# Each tests\NAME.rig is then built into build\tests\NAME.exe, from the
# repository's root, whose rig.lock lets the tests #import "json";, and
# run. A test prints its failures and a last line of counts, and exits with
# status 1 when a check fails or memory isn't freed
# (tests\support\check.rig). The script exits with status 1 when any test
# fails to build or run.
#
# The unit tests are the module's #test procedures (src\tests.rig), which
# `rig test .` builds into .build\json-test.exe and runs, after the fetch;
# they count as one more test program.
param([string]$Rig = "rig")

# A path is taken from the current directory, before the script moves to
# the root.
if (Test-Path $Rig) { $Rig = (Resolve-Path $Rig).Path }
Set-Location (Join-Path $PSScriptRoot "..")
New-Item -ItemType Directory -Force build\tests | Out-Null

& $Rig version
if ($LASTEXITCODE -ne 0) { Write-Error "run.ps1: can't run '$Rig'; give rig's path with -Rig"; exit 1 }
& $Rig fetch
if ($LASTEXITCODE -ne 0) { Write-Error "run.ps1: rig fetch couldn't put json's dependencies in the cache"; exit 1 }

$failed = 0
$total = 1
& $Rig test .
if ($LASTEXITCODE -ne 0) {
    Write-Output "unit tests: failed"
    $failed = 1
}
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
