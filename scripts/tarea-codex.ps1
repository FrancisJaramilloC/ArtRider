# Ejecuta UNA tarea chica con Codex en un worktree aparte, sin commit ni push.
# Uso:  scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles
#       scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles -Simular
#       Opciones: -Modelo gpt-6.2-sol (por defecto) | -Esfuerzo low|medium|high|xhigh | -Avisar (Discord) | -TiempoMaxMin 1..60
# La tarea puede traer: 'Archivos nuevos permitidos:' (sin esa linea no se aceptan archivos nuevos),
# 'Solo lectura (referencia):' y 'Limite de diff:' (por defecto 300 lineas cambiadas, maximo 600).
# Salida corta: una linea de estado y, si hay fallo, las ultimas lineas utiles.
# Codex trabaja en C:\dev\ArtRider-worktrees\<rama>, que no contiene .env (no estan versionados).
# Su registro queda en C:\dev\ArtRider-worktrees\<rama>.log (fuera del worktree).
# Autenticacion: Codex debe tener la sesion guardada (codex login). Se quitan del entorno las
# variables con KEY, SECRET, TOKEN, PASSWORD, WEBHOOK, SUPABASE, DISCORD, PW_ o DB_URL, asi que no
# funciona una autenticacion por variable de entorno.
# Nada de esto es una frontera de seguridad: el filtro de palabras y de rutas es por texto.
param(
    [Parameter(Mandatory = $true)][string]$Tarea,
    [Parameter(Mandatory = $true)][string]$Rama,
    [ValidateRange(1, 60)][int]$TiempoMaxMin = 20,
    [ValidatePattern('^[a-z0-9][a-z0-9._-]*$')][string]$Modelo = 'gpt-6.2-sol',
    [ValidateSet('', 'low', 'medium', 'high', 'xhigh')][string]$Esfuerzo = '',
    [switch]$Avisar,
    [switch]$Simular
)

# Continue (no Stop): en Windows PowerShell 5.1 el stderr de git (por ejemplo "Preparing worktree")
# se vuelve error terminal con Stop. Los fallos se comprueban a mano con $LASTEXITCODE.
$ErrorActionPreference = 'Continue'
# $PSScriptRoot no se usa dentro de param() (llega vacio en algunos procesos de Windows PowerShell 5.1):
# se calcula aqui, con respaldo a $MyInvocation.
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Raiz = Split-Path -Parent $DirectorioScript
$Trabajos = 'C:\dev\ArtRider-worktrees'
$PatronSensible = '(?i)KEY|SECRET|TOKEN|PASSWORD|WEBHOOK|SUPABASE|DISCORD|^PW_|DB_URL'

# Capas con logica delicada (sesion, dinero, base): no se dan a Codex. Cuenta estar dentro de ellas,
# ser una de ellas o ser una carpeta que las contiene (por ejemplo artrider-mobile/src).
$CapasDelicadas = @(
    'artrider-mobile/src/services',
    'artrider-mobile/src/contexts',
    'artrider-mobile/src/components/payment',
    'artrider-mobile/src/utils/pricing.ts',
    'artrider-mobile/src/utils/earnings.ts',
    'artrider-mobile/src/app/checkout'
)

# El webhook se guarda en una variable del script ANTES de limpiar el entorno; solo se usa con -Avisar.
$webhookGuardado = $env:DISCORD_WEBHOOK_URL_ARTRIDER
function Send-Aviso([string]$Texto) {
    if (-not $Avisar -or -not $webhookGuardado) { return }
    try {
        $env:DISCORD_WEBHOOK_URL_ARTRIDER = $webhookGuardado
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'scripts\avisar-discord.ps1') -Mensaje $Texto 2>&1 | Out-Null
    } catch { } finally { Remove-Item -LiteralPath 'Env:DISCORD_WEBHOOK_URL_ARTRIDER' -ErrorAction SilentlyContinue }
}

function Stop-Tarea([string]$Estado, [string[]]$Detalle) {
    Write-Output "TAREA: $Estado"
    Send-Aviso "Codex, rama ${Rama}: $Estado"
    if ($Detalle) { $Detalle | Select-Object -First 30 | ForEach-Object { Write-Output $_ } }
    exit 1
}

function Test-TocaCapaDelicada([string]$Ruta) {
    $r = $Ruta.ToLowerInvariant().TrimEnd('/')
    foreach ($capa in $CapasDelicadas) {
        if ($r -eq $capa -or $r.StartsWith("$capa/") -or $capa.StartsWith("$r/")) { return $true }
    }
    return $false
}

# 1. Validaciones previas (sin gastar modelo)
if ($Rama -notmatch '^(feat|fix|chore|docs|test)/[a-z0-9][a-z0-9._-]*$') {
    Stop-Tarea 'RECHAZADA' @("Rama invalida: usa feat|fix|chore|docs|test/nombre-en-minusculas.")
}
$rutaTarea = if ([IO.Path]::IsPathRooted($Tarea)) { $Tarea } else { Join-Path $Raiz $Tarea }
$rutaTarea = [IO.Path]::GetFullPath($rutaTarea)
$carpetaTareas = [IO.Path]::GetFullPath((Join-Path $Raiz 'docs\tareas')) + '\'
if (-not $rutaTarea.StartsWith($carpetaTareas, [StringComparison]::OrdinalIgnoreCase) -or $rutaTarea -notmatch '\.md$') {
    Stop-Tarea 'RECHAZADA' @('La tarea debe ser un archivo .md dentro de docs/tareas/.')
}
if (-not (Test-Path -LiteralPath $rutaTarea)) { Stop-Tarea 'RECHAZADA' @("No existe $Tarea.") }
$lineas = @(Get-Content -LiteralPath $rutaTarea -Encoding UTF8)

# El filtro mira lo que la tarea PIDE. Las lineas de rutas permitidas y de lo prohibido no cuentan
# como pedido (por ejemplo "screens/auth" es una carpeta de pantallas, y Prohibido lista lo que no se toca).
$lineasDeRutas = '^\s*(Prohibido|Alcance|Archivos nuevos permitidos|Solo lectura[^:]*)\s*:'
$sinProhibido = ($lineas | Where-Object { $_ -notmatch $lineasDeRutas }) -join "`n"
$delicado = 'pago|cobro|reembols|kushki|\bRLS\b|\bSQL\b|migraci|edge function|supabase|llave|secret|token|contrase|auth|\.env|produccion|producci.n'
if ($sinProhibido -match "(?i)$delicado") {
    Stop-Tarea 'RECHAZADA' @('La tarea menciona un bloque delicado (pagos, RLS, SQL, Edge Functions, llaves o auth).',
        'Esos bloques los hace Claude Code con planificador-critico, no Codex.')
}
$lineaAlcance = $lineas | Where-Object { $_ -match '^\s*Alcance\s*:' } | Select-Object -First 1
if (-not $lineaAlcance) { Stop-Tarea 'RECHAZADA' @('Falta la linea "Alcance:" con las carpetas o archivos permitidos.') }
$permitidos = @(($lineaAlcance -replace '^\s*Alcance\s*:\s*', '') -split ',' |
    ForEach-Object { ($_.Trim() -replace '\\', '/').TrimEnd('/') } | Where-Object { $_ })
if ($permitidos.Count -eq 0 -or ($permitidos | Where-Object { $_ -notmatch '^artrider-mobile/(src|tests)(/|$)' })) {
    Stop-Tarea 'RECHAZADA' @('El alcance debe estar dentro de artrider-mobile/src o artrider-mobile/tests.')
}
if ($permitidos | Where-Object { $_ -match '(^|/)\.\.?(/|$)' }) {
    Stop-Tarea 'RECHAZADA' @('El alcance no puede llevar "." ni ".." como segmento.')
}
$delicadas = @($permitidos | Where-Object { Test-TocaCapaDelicada $_ })
if ($delicadas.Count -gt 0) {
    Stop-Tarea 'RECHAZADA' (@('El alcance toca o contiene capas delicadas (servicios, contextos, pagos, precios o checkout):') + $delicadas)
}

$lineaNuevos = $lineas | Where-Object { $_ -match '^\s*Archivos nuevos permitidos\s*:' } | Select-Object -First 1
$nuevosPermitidos = @()
if ($lineaNuevos) {
    $nuevosPermitidos = @(($lineaNuevos -replace '^\s*Archivos nuevos permitidos\s*:\s*', '') -split ',' |
        ForEach-Object { ($_.Trim() -replace '\\', '/').TrimEnd('/') } | Where-Object { $_ -and $_ -notmatch '(?i)^(ninguno|ninguna|no)$' })
}
foreach ($np in $nuevosPermitidos) {
    $dentroDelAlcance = $false
    foreach ($permitido in $permitidos) { if ($np -eq $permitido -or $np.StartsWith("$permitido/")) { $dentroDelAlcance = $true } }
    if (-not $dentroDelAlcance -or $np -match '(^|/)\.\.?(/|$)' -or (Test-TocaCapaDelicada $np)) {
        Stop-Tarea 'RECHAZADA' @("Archivo nuevo fuera del alcance o en una capa delicada: $np")
    }
}
$limiteDiff = 300
$lineaLimite = $lineas | Where-Object { $_ -match '^\s*Limite de diff\s*:' } | Select-Object -First 1
if ($lineaLimite -and ($lineaLimite -match '(\d+)')) { $limiteDiff = [int]$Matches[1] }
if ($limiteDiff -lt 1 -or $limiteDiff -gt 600) { Stop-Tarea 'RECHAZADA' @('Limite de diff fuera de rango (1 a 600 lineas).') }

$id = [IO.Path]::GetFileNameWithoutExtension($Tarea)
$destino = Join-Path $Trabajos ($Rama -replace '/', '-')
$registro = "$destino.log"

if ($Simular) {
    Write-Output "SIMULACION OK: tarea $id, rama $Rama, worktree $destino"
    Write-Output "Alcance permitido: $($permitidos -join ', ')"
    Write-Output "Archivos nuevos permitidos: $(if ($nuevosPermitidos.Count) { $nuevosPermitidos -join ', ' } else { 'ninguno' })"
    Write-Output "Modelo: $Modelo | esfuerzo: $(if ($Esfuerzo) { $Esfuerzo } else { 'por defecto' }) | limite de diff: $limiteDiff lineas | tiempo maximo: $TiempoMaxMin min"
    Write-Output 'No se creo nada ni se llamo a Codex.'
    exit 0
}

# 2. Entorno limpio: desde aqui todo lo que se lance (pnpm, Codex, verificar.ps1) hereda un entorno
# sin llaves ni webhooks. Solo afecta a este proceso, no al de quien lo lanzo.
Get-ChildItem Env: | Where-Object { $_.Name -match $PatronSensible } |
    ForEach-Object { Remove-Item -LiteralPath ("Env:" + $_.Name) -ErrorAction SilentlyContinue }

# 3. Worktree desde develop actualizado
Push-Location $Raiz
try {
    cmd /d /c "git fetch origin develop 2>&1" | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo hacer git fetch origin develop.') }
    if (Test-Path -LiteralPath $destino) { Stop-Tarea 'RECHAZADA' @("Ya existe $destino. Revisalo o borralo a mano.") }
    New-Item -ItemType Directory -Force $Trabajos | Out-Null
    cmd /d /c "git worktree add -b $Rama `"$destino`" origin/develop 2>&1" | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo crear el worktree (la rama ya existe?).') }
} finally { Pop-Location }
$baseSha = [string](cmd /d /c "git -C `"$destino`" rev-parse HEAD 2>&1" | Select-Object -First 1)

Push-Location (Join-Path $destino 'artrider-mobile')
try {
    cmd /d /c "pnpm.cmd install --frozen-lockfile 2>&1" | Out-Null
    $codigoInstalacion = $LASTEXITCODE
} finally { Pop-Location }
if ($codigoInstalacion -ne 0) { Stop-Tarea 'FALLO' @("pnpm install fallo en el worktree $destino.") }

# 4. Prompt para Codex: reglas + tarea (archivo temporal en UTF-8, fuera del worktree)
$prompt = @"
Lee AGENTS.md. Trabajas en la rama $Rama dentro de este worktree. Haz solo la tarea de abajo.
No hagas commit ni push, usa pnpm.cmd, y al terminar corre scripts/verificar.ps1 y escribe resumen.md
(maximo 15 lineas: que cambiaste, que archivos, que comprobaste, que no pudiste hacer).
Si necesitas salir del alcance, detente y dilo en resumen.md.
Limite de cambio: $limiteDiff lineas. Si la tarea pide consultar al agente asesor, hazlo antes de empezar y antes de terminar.

$($lineas -join "`n")
"@
$archivoPrompt = Join-Path ([IO.Path]::GetTempPath()) ("tarea-codex-$id-" + [guid]::NewGuid().ToString('N') + '.txt')
[IO.File]::WriteAllText($archivoPrompt, $prompt, (New-Object Text.UTF8Encoding $false))

# 5. Codex con tiempo maximo. Si se agota, se termina el proceso y todos sus hijos.
$extraEsfuerzo = if ($Esfuerzo) { "-c model_reasoning_effort=$Esfuerzo " } else { '' }
$comando = "codex.cmd exec -m $Modelo ${extraEsfuerzo}--sandbox workspace-write -c shell_environment_policy.inherit=core -C `"$destino`" - < `"$archivoPrompt`" > `"$registro`" 2>&1"
$proceso = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/d', '/c', $comando) -WorkingDirectory $destino -PassThru -WindowStyle Hidden
$null = $proceso.Handle
if (-not $proceso.WaitForExit($TiempoMaxMin * 60 * 1000)) {
    cmd /d /c "taskkill /PID $($proceso.Id) /T /F 2>&1" | Out-Null
    Remove-Item -LiteralPath $archivoPrompt -ErrorAction SilentlyContinue
    Stop-Tarea 'FALLO' @("Codex supero $TiempoMaxMin minutos; se termino su proceso y sus hijos. Revisa $destino.")
}
Remove-Item -LiteralPath $archivoPrompt -ErrorAction SilentlyContinue
if ($proceso.ExitCode -ne 0) {
    $ultimas = if (Test-Path -LiteralPath $registro) { @(Get-Content -LiteralPath $registro -Tail 15) } else { @() }
    Stop-Tarea 'FALLO' (@("Codex termino con codigo $($proceso.ExitCode). Registro: $registro") + $ultimas)
}

# 6. Comprobar que no hizo commit y que no salio del alcance (incluye archivos ignorados por git)
Push-Location $destino
try {
    $cabezaActual = [string](cmd /d /c "git rev-parse HEAD 2>&1" | Select-Object -First 1)
    $estado = @(cmd /d /c "git status --porcelain --untracked-files=all --ignored 2>&1")
} finally { Pop-Location }
if ($cabezaActual -ne $baseSha) {
    Stop-Tarea 'FALLO' @('Codex cambio el HEAD (hizo commit o cambio de rama). No se acepta: revisa el worktree a mano.')
}
$cambiados = @($estado | ForEach-Object { ($_ -replace '^\s*\S+\s+', '').Trim('"') -replace '\\', '/' } |
    Where-Object { $_ -and $_ -ne 'resumen.md' -and $_ -notmatch '(^|/)(node_modules|\.expo)(/|$)' })
$fuera = @()
foreach ($ruta in $cambiados) {
    $dentro = $false
    foreach ($permitido in $permitidos) {
        if ($ruta -eq $permitido -or $ruta.StartsWith("$permitido/")) { $dentro = $true }
    }
    if (-not $dentro -or (Test-TocaCapaDelicada $ruta)) { $fuera += $ruta }
}
if ($fuera.Count -gt 0) {
    $avisoDeps = @($fuera | Where-Object { $_ -match '(^|/)(package\.json|pnpm-lock\.yaml)$' })
    $extra = if ($avisoDeps.Count -gt 0) { @('Se tocaron dependencias (package.json o pnpm-lock.yaml): no se permite en ninguna tarea.') } else { @() }
    Stop-Tarea 'FUERA DE ALCANCE' (@('Codex toco archivos no permitidos (no se unio nada):') + $fuera + $extra)
}

# 6b. Archivos nuevos: solo los listados en 'Archivos nuevos permitidos' (sin esa linea, ninguno)
$nuevos = @($estado | Where-Object { $_ -match '^(\?\?|!!) ' } |
    ForEach-Object { ($_ -replace '^\S+\s+', '').Trim('"') -replace '\\', '/' } |
    Where-Object { $_ -and $_ -ne 'resumen.md' -and $_ -notmatch '(^|/)(node_modules|\.expo)(/|$)' })
$nuevosFuera = @()
foreach ($ruta in $nuevos) {
    $permitidoNuevo = $false
    foreach ($np in $nuevosPermitidos) { if ($ruta -eq $np -or $ruta.StartsWith("$np/")) { $permitidoNuevo = $true } }
    if (-not $permitidoNuevo) { $nuevosFuera += $ruta }
}
if ($nuevosFuera.Count -gt 0) {
    Stop-Tarea 'FUERA DE ALCANCE' (@('Codex creo archivos nuevos que la tarea no permite (campo "Archivos nuevos permitidos"):') + $nuevosFuera)
}

# 6c. Tamano del cambio: lineas agregadas y quitadas en archivos versionados, mas las lineas de archivos nuevos
$lineasCambiadas = 0
Push-Location $destino
try {
    $numstat = @(cmd /d /c "git diff --numstat HEAD 2>&1")
} finally { Pop-Location }
foreach ($fila in $numstat) { if ($fila -match '^(\d+)\s+(\d+)\s+') { $lineasCambiadas += [int]$Matches[1] + [int]$Matches[2] } }
foreach ($ruta in $nuevos) {
    $archivoNuevo = Join-Path $destino $ruta
    if (Test-Path -LiteralPath $archivoNuevo -PathType Leaf) { $lineasCambiadas += @(Get-Content -LiteralPath $archivoNuevo -ErrorAction SilentlyContinue).Count }
}
if ($lineasCambiadas -gt $limiteDiff) {
    Stop-Tarea 'DIFF EXCEDIDO' @("El cambio suma $lineasCambiadas lineas (limite $limiteDiff). No se unio nada: divide la tarea en tramos.")
}

# 7. Verificacion (con el mismo entorno limpio) y resumen
$verif = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'scripts\verificar.ps1') -Raiz $destino 2>&1
$verifOk = ($LASTEXITCODE -eq 0)
$resumen = Join-Path $destino 'resumen.md'
$estadoFinal = "TAREA ${id}: LISTA PARA REVISION | rama $Rama | archivos $($cambiados.Count) | lineas $lineasCambiadas | verificar $(if ($verifOk) { 'OK' } else { 'FALLO' })"
Write-Output $estadoFinal
Send-Aviso $estadoFinal
Write-Output "Worktree: $destino"
Write-Output "Registro de Codex: $registro"
if (-not $verifOk) { $verif | Select-Object -First 25 | ForEach-Object { Write-Output $_ } }
if (Test-Path -LiteralPath $resumen) { Get-Content -LiteralPath $resumen -Encoding UTF8 | Select-Object -First 15 | ForEach-Object { Write-Output $_ } }
else { Write-Output 'Codex no dejo resumen.md.' }
exit $(if ($verifOk) { 0 } else { 1 })
