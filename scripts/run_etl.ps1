param(
    [Parameter(Mandatory=$true)][string]$Server,
    [switch]$TrustServerCertificate
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) { throw 'sqlcmd is required.' }
$files = @('sql/etl/11_stage_snapshot.sql')
foreach ($table in @('branch','product','retailer_contact','order_header','order_details')) {
    $files += "sql/etl/20_scd2_$table.sql"
}
foreach ($dim in @('branch','date','product','retailercontact')) {
    $files += "sql/etl/30_dim_$dim.sql"
}
$files += @('sql/etl/40_fact_sales.sql','sql/validation/01_reconcile.sql')
foreach ($relative in $files) {
    Write-Host "Running $relative"
    $argsList = @('-S',$Server,'-E','-b','-i',(Join-Path $Root $relative))
    if ($TrustServerCertificate) { $argsList += '-C' }
    & sqlcmd @argsList
    if ($LASTEXITCODE -ne 0) { throw "ETL stopped on $relative (exit $LASTEXITCODE)." }
}
Write-Host 'ETL and reconciliation completed.'
