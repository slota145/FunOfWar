<#
Runs every headless test (tests/test_*.gd) on Windows and sums up (the same as tests/run_tests.sh).
Usage:  powershell -ExecutionPolicy Bypass -File tests/run_tests.ps1 [-Godot <path to the console .exe>]
The Godot path can also come from the GODOT environment variable.
#>
param([string]$Godot = $env:GODOT)

$project = Split-Path -Parent $PSScriptRoot
if (-not $Godot -or -not (Test-Path $Godot)) {
    Write-Host "Podaj ścieżkę do Godota: -Godot <plik _console.exe> albo zmienna GODOT" -ForegroundColor Red
    exit 2
}
$out = Join-Path ([System.IO.Path]::GetTempPath()) "fun_of_war_tests"
New-Item -ItemType Directory -Force $out | Out-Null

Write-Host "Import zasobów..."
$p = Start-Process $Godot -ArgumentList "--headless", "--path", "`"$project`"", "--import" -PassThru -NoNewWindow `
    -RedirectStandardOutput "$out\import_out.txt" -RedirectStandardError "$out\import_err.txt"
$p.WaitForExit(300000) | Out-Null

$failed = 0
foreach ($test in Get-ChildItem (Join-Path $PSScriptRoot "test_*.gd")) {
    $name = $test.Name
    if ($name -eq "test_base.gd") { continue }
    $arguments = @("--headless", "--path", "`"$project`"", "-s", "res://tests/$name")
    if ($name -eq "test_updater.gd") { $arguments += @("--", "--with-updates") }
    $p = Start-Process $Godot -ArgumentList $arguments -PassThru -NoNewWindow `
        -RedirectStandardOutput "$out\$name.out.txt" -RedirectStandardError "$out\$name.err.txt"
    if (-not $p.WaitForExit(180000)) { $p.Kill(); Write-Host "[CZAS] $name" -ForegroundColor Red; $failed++; continue }
    $text = @(Get-Content "$out\$name.out.txt", "$out\$name.err.txt" -Encoding UTF8)
    $errors = $text | Select-String "SCRIPT ERROR|Parse Error|Failed to load script|Attempted to|Error calling"
    $bad = $text | Select-String -CaseSensitive "^FAIL"
    if ($p.ExitCode -ne 0 -or $errors -or $bad) {
        $failed++
        Write-Host "[BŁĄD] $name" -ForegroundColor Red
        $bad | ForEach-Object { Write-Host "    $_" }
        $errors | Select-Object -First 5 | ForEach-Object { Write-Host "    $_" }
    } else {
        $good = ($text | Select-String -CaseSensitive "^OK").Count
        Write-Host "[OK]   $name ($good)" -ForegroundColor Green
    }
}
Write-Host ""
if ($failed -eq 0) { Write-Host "Wszystkie testy przeszły." -ForegroundColor Green } else { Write-Host "Nieudane: $failed" -ForegroundColor Red }
exit $failed
