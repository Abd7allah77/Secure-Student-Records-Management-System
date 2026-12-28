# Run all SRMS database scripts in order. Usage:  .\Run_All_Scripts.ps1 -Server "localhost\SQLEXPRESS"
param([string]$Server = "localhost\SQLEXPRESS")
$dir = Join-Path $PSScriptRoot "01_Database"
Get-ChildItem $dir -Filter *.sql | Sort-Object Name | ForEach-Object {
    Write-Host "Running $($_.Name) ..." -ForegroundColor Cyan
    sqlcmd -S $Server -E -C -b -f 65001 -i $_.FullName
    if ($LASTEXITCODE -ne 0) { Write-Host "FAILED: $($_.Name)" -ForegroundColor Red; exit 1 }
}
Write-Host "Done. Database SecureStudentDB is ready." -ForegroundColor Green
