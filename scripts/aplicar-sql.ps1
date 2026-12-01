# Única vía para cambiar la base REAL: respaldo, SQL en una transacción, verificación y reversión.
# Uso:  scripts/aplicar-sql.ps1 -Sql cambio.sql -Reversion revertir.sql -Verificacion verificar.sql [-Simular]
#   - Los .sql NO llevan BEGIN/COMMIT: el script los envuelve en una transacción (psql -1).
#   - verificar.sql es de solo lectura y debe lanzar un error (RAISE EXCEPTION) si algo quedó mal.
#   - -Simular valida los archivos sin conectarse.
# Necesita psql, pg_dump, pg_restore y la variable de usuario SUPABASE_DB_URL_ARTRIDER (nunca en el repo).
param(
    [Parameter(Mandatory = $true)][string]$Sql,
    [Parameter(Mandatory = $true)][string]$Reversion,
    [Parameter(Mandatory = $true)][string]$Verificacion,
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$Respaldos = 'C:\dev\ArtRider-respaldos'
$aviso = Join-Path $PSScriptRoot 'avisar-discord.ps1'

function Stop-Sql([string]$Motivo) { Write-Output "NO APLICADO: $Motivo"; exit 1 }

foreach ($archivo in $Sql, $Reversion, $Verificacion) {
    if (-not (Test-Path $archivo)) { Stop-Sql "no existe $archivo." }
    $texto = ([IO.File]::ReadAllText((Resolve-Path $archivo).Path)) -replace '(?s)/\*.*?\*/', '' -replace '(?m)--.*$', ''
    if (-not $texto.Trim()) { Stop-Sql "$archivo esta vacio." }
    # Un control de transaccion propio romperia el "todo o nada"; las ordenes \ de psql pueden ejecutar programas.
    if ($texto -match '(?im)(^|;)\s*(begin(\s+(transaction|work))?|commit|rollback|end(\s+(transaction|work))?|start\s+transaction)\s*;') { Stop-Sql "$archivo trae BEGIN/COMMIT/ROLLBACK." }
    if ($texto -match '(?m)^\s*\\') { Stop-Sql "$archivo trae meta-comandos de psql." }
    if ($texto -match '(?i)\b(drop\s+(table|schema|database)|truncate)\b') { Stop-Sql "$archivo es destructivo (DROP/TRUNCATE): lo ejecuta Emilio." }
}
if ($Simular) { Write-Output 'Archivos validos (simulacion, sin conexion).'; exit 0 }

$url = [Environment]::GetEnvironmentVariable('SUPABASE_DB_URL_ARTRIDER', 'User')
if (-not $url) { Stop-Sql 'falta la variable de usuario SUPABASE_DB_URL_ARTRIDER.' }
foreach ($programa in 'psql', 'pg_dump', 'pg_restore') {
    if (-not (Get-Command $programa -ErrorAction SilentlyContinue)) { Stop-Sql "falta $programa (cliente de PostgreSQL)." }
}

New-Item -ItemType Directory -Force $Respaldos | Out-Null
$nombre = '{0:yyyy-MM-dd_HHmmss}_{1}' -f (Get-Date), [IO.Path]::GetFileNameWithoutExtension($Sql)
$carpeta = Join-Path $Respaldos $nombre
New-Item -ItemType Directory -Force $carpeta | Out-Null
Copy-Item $Sql, $Reversion, $Verificacion $carpeta

$copia = Join-Path $carpeta 'antes.dump'
pg_dump --dbname=$url --format=custom --no-owner --schema=public --schema=auth --file=$copia
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $copia) -or (Get-Item $copia).Length -eq 0) { Stop-Sql 'fallo el respaldo.' }
pg_restore --list $copia | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Sql 'el respaldo no se puede leer.' }

psql $url -X -v ON_ERROR_STOP=1 -1 -q -f $Sql
if ($LASTEXITCODE -ne 0) { Stop-Sql "el SQL fallo y se deshizo la transaccion. Respaldo en $carpeta" }

psql $url -X -v ON_ERROR_STOP=1 -1 -q -f $Verificacion
if ($LASTEXITCODE -ne 0) {
    psql $url -X -v ON_ERROR_STOP=1 -1 -q -f $Reversion
    $estado = if ($LASTEXITCODE -eq 0) { 'revertido' } else { 'LA REVERSION TAMBIEN FALLO' }
    & $aviso -Mensaje "SQL $nombre fallo la verificacion: $estado. Respaldo en $carpeta"
    Write-Output "Verificacion fallida: $estado. Respaldo en $carpeta"
    exit 1
}
& $aviso -Mensaje "SQL $nombre aplicado y verificado. Respaldo en $carpeta"
Write-Output "Aplicado y verificado. Respaldo y reversion en $carpeta"
exit 0
