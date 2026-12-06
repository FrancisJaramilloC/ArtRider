# Ejecuta UNA tarea chica con Codex en un worktree aparte, sin commit ni push.
# Uso:  scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles
#       scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles -Simular
#       Opciones: -Modelo gpt-6.2-sol (por defecto) | -Esfuerzo low|medium|high|xhigh | -Avisar (Discord) | -TiempoMaxMin 1..60
# La tarea puede traer: 'Archivos nuevos permitidos:' (sin esa linea no se aceptan archivos nuevos),
# 'Solo lectura (referencia):' y 'Limite de diff:' (por defecto y maximo 300 lineas cambiadas).
# Salida corta: una linea de estado y, si hay fallo, las ultimas lineas utiles.
# Codex trabaja en C:\dev\ArtRider-worktrees\<rama>, que no contiene .env (no estan versionados).
# Su registro queda en C:\dev\ArtRider-worktrees\<rama>.log (fuera del worktree).
# El registro y el prompt quedan fuera del worktree a proposito: los escribe el script.
# Autenticacion: Codex debe tener la sesion guardada (codex login). Se quitan del entorno las
# variables con KEY, SECRET, TOKEN, PASSWORD, WEBHOOK, SUPABASE, DISCORD, PW_, DB_URL, KUSHKI,
# PRIVATE o CREDENTIAL, asi que no funciona una autenticacion por variable de entorno.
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
$PatronSensible = '(?i)KEY|SECRET|TOKEN|PASSWORD|WEBHOOK|SUPABASE|DISCORD|PW_|DB_URL|KUSHKI|PRIVATE|CREDENTIAL'

# Capas con logica delicada (sesion, dinero, base): no se dan a Codex. Cuenta estar dentro de ellas,
# ser una de ellas o ser una carpeta que las contiene (por ejemplo artrider-mobile/src).
$CapasDelicadas = @(
    'artrider-mobile/src/services',
    'artrider-mobile/src/contexts',
    'artrider-mobile/src/components/payment',
    'artrider-mobile/src/utils/pricing.ts',
    'artrider-mobile/src/utils/earnings.ts',
    'artrider-mobile/src/app/checkout',
    'artrider-mobile/src/app/cart.tsx',
    'artrider-mobile/src/app/provider/earnings.tsx',
    'artrider-mobile/src/components/auth',
    'artrider-mobile/src/app/(auth)',
    'artrider-mobile/src/app/auth',
    'artrider-mobile/src/screens/auth',
    'artrider-mobile/src/hooks/useauth.ts',
    'artrider-mobile/src/components/bookings/bookinglistcard.tsx',
    'artrider-mobile/src/components/bookings/ordergroupcard.tsx',
    'artrider-mobile/src/components/bookings/orderlinerow.tsx',
    'artrider-mobile/src/components/cart',
    'artrider-mobile/src/components/checkout',
    'artrider-mobile/src/components/detail/addtocartsheet.tsx',
    'artrider-mobile/src/components/detail/detailcartfooter.tsx',
    'artrider-mobile/src/components/provider/bookingactions.tsx',
    'artrider-mobile/src/components/provider/wizardparts.tsx',
    'artrider-mobile/src/hooks/usecartmembership.ts',
    'artrider-mobile/src/hooks/usepaymentguard.ts',
    'artrider-mobile/src/hooks/usepricechange.ts',
    'artrider-mobile/src/screens/bookings/clientbookingdetailscreen.tsx',
    'artrider-mobile/src/screens/bookings/clientorderdetailscreen.tsx',
    'artrider-mobile/src/screens/cart',
    'artrider-mobile/src/screens/checkout',
    'artrider-mobile/src/screens/provider/createlistingscreen.tsx',
    'artrider-mobile/src/screens/provider/createpackagescreen.tsx',
    'artrider-mobile/src/screens/provider/earningsscreen.tsx',
    'artrider-mobile/src/screens/provider/providerbookingdetailscreen.tsx',
    'artrider-mobile/src/screens/provider/providertodayscreen.tsx',
    'artrider-mobile/src/utils/navigation.ts',
    'artrider-mobile/src/utils/orders.ts'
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
    # El diagnostico debe verse aunque se capture el resultado de la funcion que llama.
    Write-Host "TAREA: $Estado"
    Send-Aviso "Codex, rama ${Rama}: $Estado"
    if ($Detalle) { $Detalle | Select-Object -First 30 | ForEach-Object { Write-Host $_ } }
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
if ($limiteDiff -lt 1 -or $limiteDiff -gt 300) { Stop-Tarea 'RECHAZADA' @('Limite de diff fuera de rango (1 a 300 lineas).') }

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
try {
    $variablesSensibles = @(Get-ChildItem Env: -ErrorAction Stop | Where-Object { $_.Name -match $PatronSensible })
} catch {
    Stop-Tarea 'FALLO' @('No se pudo comprobar que el entorno quedo limpio.')
}
if ($variablesSensibles.Count -gt 0) {
    Stop-Tarea 'FALLO' @('Quedaron variables sensibles en el entorno. No se lanzo Codex.')
}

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
# Sin "| Select-Object -First 1": en Windows PowerShell 5.1 corta el proceso nativo y deja $LASTEXITCODE en -1.
$baseSha = git -C $destino rev-parse HEAD
if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo leer el HEAD base del worktree.') }

Push-Location (Join-Path $destino 'artrider-mobile')
try {
    cmd /d /c "pnpm.cmd install --frozen-lockfile 2>&1" | Out-Null
    $codigoInstalacion = $LASTEXITCODE
} finally { Pop-Location }
if ($codigoInstalacion -ne 0) { Stop-Tarea 'FALLO' @("pnpm install fallo en el worktree $destino.") }

# 4. Prompt para Codex: reglas + tarea (archivo UTF-8 junto al registro)
$prompt = @"
Lee AGENTS.md. Trabajas en la rama $Rama dentro de este worktree. Haz solo la tarea de abajo.
No hagas commit ni push, usa pnpm.cmd, y al terminar corre scripts/verificar.ps1 y escribe resumen.md
(maximo 15 lineas: que cambiaste, que archivos, que comprobaste, que no pudiste hacer).
Si necesitas salir del alcance, detente y dilo en resumen.md.
Limite de cambio: $limiteDiff lineas. Si la tarea pide consultar al agente asesor, hazlo antes de empezar y antes de terminar.

$($lineas -join "`n")
"@
$archivoPrompt = "$destino.prompt.txt"

# 5. Codex con tiempo maximo. Si se agota, se termina el proceso y todos sus hijos.
$extraEsfuerzo = if ($Esfuerzo) { "-c model_reasoning_effort=$Esfuerzo " } else { '' }
$comando = "codex.cmd exec -m $Modelo ${extraEsfuerzo}--sandbox workspace-write -c shell_environment_policy.inherit=core -C `"$destino`" - < `"$archivoPrompt`" > `"$registro`" 2>&1"
try {
    [IO.File]::WriteAllText($archivoPrompt, ($prompt -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
    $proceso = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/d', '/c', $comando) -WorkingDirectory $destino -PassThru -WindowStyle Hidden -ErrorAction Stop
    $null = $proceso.Handle
    if (-not $proceso.WaitForExit($TiempoMaxMin * 60 * 1000)) {
        cmd /d /c "taskkill /PID $($proceso.Id) /T /F 2>&1" | Out-Null
        Stop-Tarea 'FALLO' @("Codex supero $TiempoMaxMin minutos; se termino su proceso y sus hijos. Revisa $destino.")
    }
} catch {
    Stop-Tarea 'FALLO' @('No se pudo escribir el prompt o ejecutar Codex.')
} finally {
    Remove-Item -LiteralPath $archivoPrompt -ErrorAction SilentlyContinue
}
if ($proceso.ExitCode -ne 0) {
    $ultimas = if (Test-Path -LiteralPath $registro) { @(Get-Content -LiteralPath $registro -Tail 15) } else { @() }
    Stop-Tarea 'FALLO' (@("Codex termino con codigo $($proceso.ExitCode). Registro: $registro") + $ultimas)
}

# 6. Revisar HEAD, alcance y tamano antes y despues de verificar.
function Get-EstadoTarea {
    $cabezaActual = git -C $destino rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo comprobar el HEAD del worktree.') }
    $ramaActual = git -C $destino rev-parse --symbolic-full-name HEAD
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo comprobar la rama del worktree.') }
    if ($cabezaActual -ne $baseSha -or $ramaActual -ne "refs/heads/$Rama") {
        Stop-Tarea 'FUERA DE ALCANCE' @('Cambio el HEAD o la rama del worktree.')
    }

    # Porcelain con NUL conserva los nombres literales. En renombres, Git da primero el destino.
    $salidaEstado = @(git -C $destino status --porcelain=v1 -z --renames --untracked-files=all --ignored)
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo consultar git status en el worktree.') }
    $campos = ($salidaEstado -join "`n").Split([char]0)
    $cambiados = @()
    $sinIndice = @()
    $fuera = @()
    $nuevosFuera = @()
    $huellas = @()
    for ($i = 0; $i -lt $campos.Count - 1; $i++) {
        $entrada = $campos[$i]
        $estado = $entrada.Substring(0, 2)
        $rutaPrincipal = $entrada.Substring(3)
        $rutas = @($rutaPrincipal)
        if ($estado -match '[RC]') { $rutas += $campos[++$i] }
        $sinVersionar = $estado -in '??', '!!'
        foreach ($ruta in $rutas) {
            if ($sinVersionar -and $ruta -match '(^|/)(node_modules|\.expo)(/|$)') { continue }
            $archivo = Join-Path $destino $ruta
            $huella = if (Test-Path -LiteralPath $archivo -PathType Leaf) {
                try { (Get-FileHash -LiteralPath $archivo -ErrorAction Stop).Hash }
                catch { Stop-Tarea 'FALLO' @("No se pudo comprobar el contenido de $ruta.") }
            }
            $huellas += "$estado $ruta $huella"
            if ($ruta -eq 'resumen.md') { continue }

            $cambiados += $ruta
            $dentro = $false
            foreach ($permitido in $permitidos) {
                if ($ruta -eq $permitido -or $ruta.StartsWith("$permitido/")) { $dentro = $true }
            }
            if (-not $dentro -or (Test-TocaCapaDelicada $ruta) -or $ruta -match '(^|/)(package\.json|pnpm-lock\.yaml)$') {
                $fuera += $ruta
                continue
            }

            if ($ruta -eq $rutaPrincipal -and ($sinVersionar -or $estado -match '[AC]')) {
                $permitidoNuevo = $false
                foreach ($np in $nuevosPermitidos) {
                    if ($ruta -eq $np -or $ruta.StartsWith("$np/")) { $permitidoNuevo = $true }
                }
                if (-not $permitidoNuevo) { $nuevosFuera += $ruta }
                if ($sinVersionar) { $sinIndice += $ruta }
            }
        }
    }
    if ($fuera.Count -gt 0) {
        Stop-Tarea 'FUERA DE ALCANCE' (@('Se tocaron rutas no permitidas (incluye package.json y pnpm-lock.yaml):') + $fuera)
    }
    if ($nuevosFuera.Count -gt 0) {
        Stop-Tarea 'FUERA DE ALCANCE' (@('Hay archivos nuevos sin permiso en "Archivos nuevos permitidos":') + $nuevosFuera)
    }

    # Las altas del indice ya estan en numstat. Solo se suman aparte los archivos sin versionar.
    $numstat = @(git -C $destino diff --numstat HEAD)
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo medir el diff del worktree.') }
    $indice = @(git -C $destino diff --cached --raw --no-abbrev HEAD)
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo comprobar el indice del worktree.') }
    $lineasCambiadas = 0
    foreach ($fila in $numstat) {
        if ($fila -match '^(\d+)\s+(\d+)\s+') { $lineasCambiadas += [int]$Matches[1] + [int]$Matches[2] }
    }
    foreach ($ruta in $sinIndice) {
        $archivo = Join-Path $destino $ruta
        if (Test-Path -LiteralPath $archivo -PathType Leaf) {
            $lineasCambiadas += @(Get-Content -LiteralPath $archivo -ErrorAction SilentlyContinue).Count
        }
    }
    return @{
        Archivos = @($cambiados | Sort-Object -Unique)
        Lineas = $lineasCambiadas
        Huella = ($huellas + $indice) -join [char]0
    }
}

$antes = Get-EstadoTarea
if ($antes.Lineas -gt $limiteDiff) {
    Stop-Tarea 'DIFF EXCEDIDO' @("El cambio suma $($antes.Lineas) lineas (limite $limiteDiff). Divide la tarea en tramos.")
}

# 7. Verificacion (con el mismo entorno limpio) y resumen
$verif = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'scripts\verificar.ps1') -Raiz $destino 2>&1
$verifOk = ($LASTEXITCODE -eq 0)
$despues = Get-EstadoTarea
if ($despues.Huella -cne $antes.Huella) {
    Stop-Tarea 'FUERA DE ALCANCE' @('La verificacion cambio el estado o el contenido del worktree.')
}
$resumen = Join-Path $destino 'resumen.md'
$resultado = if ($verifOk) { 'LISTA PARA REVISION' } else { 'CON FALLO DE VERIFICACION' }
$estadoFinal = "TAREA ${id}: $resultado | rama $Rama | archivos $($despues.Archivos.Count) | lineas $($despues.Lineas) | verificar $(if ($verifOk) { 'OK' } else { 'FALLO' })"
Write-Output $estadoFinal
Send-Aviso $estadoFinal
Write-Output "Worktree: $destino"
Write-Output "Registro de Codex: $registro"
if (-not $verifOk) { $verif | Select-Object -First 25 | ForEach-Object { Write-Output $_ } }
if (Test-Path -LiteralPath $resumen) { Get-Content -LiteralPath $resumen -Encoding UTF8 | Select-Object -First 15 | ForEach-Object { Write-Output $_ } }
else { Write-Output 'Codex no dejo resumen.md.' }
exit $(if ($verifOk) { 0 } else { 1 })
