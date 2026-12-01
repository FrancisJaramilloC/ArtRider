# Resumen de consumo del día a Discord (sin gastar modelo).
# Nota: claude-usage suma todos los proyectos de este equipo, no solo ArtRider.
$ErrorActionPreference = 'Continue'
$aviso = Join-Path $PSScriptRoot 'avisar-discord.ps1'

claude-usage scan 2>$null | Out-Null
$salida = claude-usage today 2>$null
if ($LASTEXITCODE -ne 0 -or -not $salida) {
    & $aviso -Mensaje 'No se pudo leer el consumo de hoy (claude-usage).'
    exit 1
}
$resumen = ($salida | Where-Object { $_ -and $_ -notmatch '^-+$' } | ForEach-Object { $_.Trim() -replace '\s{2,}', ' ' }) -join "`n"
Write-Output $resumen
& $aviso -Mensaje "Consumo (todos los proyectos)`n$resumen"
