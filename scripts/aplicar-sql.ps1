# Única vía para cambiar la base REAL: respaldo y, en UNA sola transacción, SQL + verificación.
# Uso:  scripts/aplicar-sql.ps1 -Sql cambio.sql -Reversion revertir.sql -Verificacion verificar.sql [-Simular]
#   - Los .sql NO llevan BEGIN/COMMIT: el script los envuelve en una transacción (psql -1).
#   - verificar.sql corre en solo lectura antes de confirmar y debe lanzar un error (RAISE EXCEPTION)
#     si algo quedó mal: entonces no se confirma nada.
#   - revertir.sql queda junto al respaldo para deshacer después de confirmado.
#   - Lo destructivo (DROP de datos, TRUNCATE, DELETE/UPDATE sin WHERE, SQL dinámico) lo ejecuta Emilio.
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

# Un solo recorrido: comillas, cuerpos $$ y comentarios se reconocen en orden, para no confundirlos.
$Lexico = [regex]'(?s)(?<cadena>[Ee]''(?:\\.|''''|[^''\\])*''|''(?:''''|[^''])*'')|(?<nombre>"[^"]*")|(?<dolar>\$(?<tag>(?:[A-Za-z_]\w*)?)\$(?<cuerpo>.*?)\$\k<tag>\$)|(?<comentario>--[^\r\n]*|/\*.*?\*/)'

# Devuelve el SQL sin comentarios ni literales. -ConCuerpos conserva (ya limpios) los cuerpos $$...$$.
function Get-Codigo([string]$Texto, [switch]$ConCuerpos) {
    $evaluar = [Text.RegularExpressions.MatchEvaluator] {
        param($m)
        if ($m.Groups['cadena'].Success) { return "''" }
        if ($m.Groups['nombre'].Success) { return $m.Value }
        if ($m.Groups['dolar'].Success) {
            if ($ConCuerpos) { return ' ; ' + (Get-Codigo $m.Groups['cuerpo'].Value -ConCuerpos) + ' ; ' }
            return "''"
        }
        return ' '
    }
    return $Lexico.Replace($Texto, $evaluar)
}

foreach ($archivo in $Sql, $Reversion, $Verificacion) {
    if (-not (Test-Path $archivo)) { Stop-Sql "no existe $archivo." }
    $texto = [IO.File]::ReadAllText((Resolve-Path $archivo).Path)
    $externo = Get-Codigo $texto
    $todo = Get-Codigo $texto -ConCuerpos
    if (-not $externo.Trim()) { Stop-Sql "$archivo esta vacio." }
    # psql acepta ordenes \ a mitad de linea (\! ejecuta programas).
    if ($externo.Contains('\')) { Stop-Sql "$archivo trae '\' fuera de una cadena (meta-comandos de psql)." }
    if ($externo -match '(?i)(^|;)\s*(begin(\s+(transaction|work))?|commit|rollback|end(\s+(transaction|work))?|start\s+transaction|abort)\s*(;|$)') { Stop-Sql "$archivo trae BEGIN/COMMIT/ROLLBACK." }
    # La reversion no se ejecuta aqui (solo se guarda): deshacer un CREATE exige DROP.
    if ($archivo -eq $Reversion) { continue }
    if ($todo -match '(?i)\bdrop\s+(table|schema|database|column|type|sequence|materialized\s+view|owned|role|extension)\b|\btruncate\b|\balter\s+table\b[^;]*\bdrop\b(?!\s+(constraint|not\s+null|default|policy))') {
        Stop-Sql "$archivo es destructivo (DROP/TRUNCATE): lo ejecuta Emilio."
    }
    if ($todo -match '(?i)\bdrop\b[^;]*\bcascade\b') { Stop-Sql "$archivo usa DROP con CASCADE: lo ejecuta Emilio." }
    if ($todo -match '(?i)\bexecute\s+(?!function\b|procedure\b|on\b)(format\b|''|\w+\s*(;|\|\||using\b))') { Stop-Sql "$archivo usa SQL dinamico (EXECUTE): lo ejecuta Emilio." }
    foreach ($sentencia in ($todo -split ';')) {
        $borra = $sentencia -match '(?i)\bdelete\s+from\b'
        $actualiza = $sentencia -match '(?i)\bupdate\s+(only\s+)?[\w."]+(\s+(as\s+)?\w+)?\s+set\b'
        if (($borra -or $actualiza) -and $sentencia -notmatch '(?i)\bwhere\b') { Stop-Sql "$archivo tiene DELETE o UPDATE sin WHERE." }
    }
}
if ($Simular) { Write-Output 'Archivos validos (simulacion, sin conexion).'; exit 0 }

$url = [Environment]::GetEnvironmentVariable('SUPABASE_DB_URL_ARTRIDER', 'User')
if (-not $url) { Stop-Sql 'falta la variable de usuario SUPABASE_DB_URL_ARTRIDER.' }
foreach ($programa in 'psql', 'pg_dump', 'pg_restore') {
    if (-not (Get-Command $programa -ErrorAction SilentlyContinue)) { Stop-Sql "falta $programa (cliente de PostgreSQL)." }
}
try { $uri = [Uri]$url; $credencial = $uri.UserInfo.Split(':', 2) } catch { Stop-Sql 'la cadena de conexion no se pudo interpretar.' }
if ($uri.Scheme -notmatch '^postgres(ql)?$' -or $credencial.Count -ne 2) { Stop-Sql 'la cadena debe ser postgresql://usuario:clave@host:puerto/base' }

New-Item -ItemType Directory -Force $Respaldos | Out-Null
$nombre = '{0:yyyy-MM-dd_HHmmss}_{1}' -f (Get-Date), [IO.Path]::GetFileNameWithoutExtension($Sql)
$carpeta = Join-Path $Respaldos $nombre
New-Item -ItemType Directory -Force $carpeta | Out-Null
Copy-Item $Sql, $Reversion, $Verificacion $carpeta

$codigo = 1
try {
    # La clave viaja por variables del proceso, no como argumento visible en la lista de procesos.
    $env:PGHOST = $uri.Host
    $env:PGPORT = if ($uri.Port -gt 0) { $uri.Port } else { 5432 }
    $env:PGUSER = [Uri]::UnescapeDataString($credencial[0])
    $env:PGPASSWORD = [Uri]::UnescapeDataString($credencial[1])
    $env:PGDATABASE = $uri.AbsolutePath.TrimStart('/')
    $env:PGSSLMODE = 'require'

    $copia = Join-Path $carpeta 'antes.dump'
    pg_dump --format=custom --no-owner --schema=public --schema=auth --file=$copia
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $copia) -or (Get-Item $copia).Length -eq 0) { Stop-Sql 'fallo el respaldo.' }
    pg_restore --list $copia | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Sql 'el respaldo no se puede leer.' }

    psql -X -v ON_ERROR_STOP=1 -1 -q -f $Sql -c 'SET TRANSACTION READ ONLY' -f $Verificacion
    $codigo = $LASTEXITCODE
} finally {
    Remove-Item Env:PGPASSWORD, Env:PGHOST, Env:PGPORT, Env:PGUSER, Env:PGDATABASE, Env:PGSSLMODE -ErrorAction SilentlyContinue
}

if ($codigo -ne 0) {
    & $aviso -Mensaje "SQL $nombre NO aplicado (fallo el cambio o la verificacion; no se confirmo nada)."
    Stop-Sql "fallo el cambio o la verificacion; la transaccion se deshizo. Respaldo en $carpeta"
}
& $aviso -Mensaje "SQL $nombre aplicado y verificado. Respaldo en $carpeta"
Write-Output "Aplicado y verificado. Respaldo y reversion en $carpeta"
exit 0
