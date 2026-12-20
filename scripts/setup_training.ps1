param(
    [Parameter(Mandatory=$true)][string]$Server,
    [switch]$TrustServerCertificate
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'sqlcmd is required. Install SQL Server command-line utilities.' }
function Invoke-SqlFile([string]$RelativePath) {
    $path = Join-Path $Root $RelativePath
    $argsList = @('-S', $Server, '-E', '-b', '-i', $path)
    if ($TrustServerCertificate) { $argsList += '-C' }
    Write-Host "Running $RelativePath"
    & sqlcmd @argsList
    if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed on $RelativePath (exit $LASTEXITCODE)." }
}
Write-Host 'Fresh isolated development instance only. Existing GoVentes databases are refused.'
Invoke-SqlFile 'sql/setup/00_preflight.sql'
Invoke-SqlFile 'data/training/00_create_database.sql'
foreach ($table in @('branch','product','retailer_contact','order_header','order_details')) {
    Invoke-SqlFile "data/training/$table.sql"
}
Invoke-SqlFile 'sql/setup/01_create_layers.sql'
Invoke-SqlFile 'sql/setup/02_create_datamart.sql'
Write-Host 'Bootstrap finished. Run the SSIS package or run_etl.ps1, then verify the results.'
