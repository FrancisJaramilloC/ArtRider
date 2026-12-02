# Ejecuta UNA tarea chica con Codex en un worktree aparte, sin commit ni push.
# Uso:  scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles
#       scripts/tarea-codex.ps1 -Tarea docs\tareas\t01.md -Rama fix/areas-tactiles -Simular
# Salida corta: una linea de estado y, si hay fallo, las ultimas lineas utiles.
# Codex trabaja en C:\dev\ArtRider-worktrees\<rama>, que no contiene .env (no estan versionados).
# Nada de esto es una frontera de seguridad: el filtro de palabras y de rutas es por texto.
param(
    [Parameter(Mandatory = $true)][string]$Tarea,
    [Parameter(Mandatory = $true)][string]$Rama,
    [int]$TiempoMaxMin = 20,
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

function Stop-Tarea([string]$Estado, [string[]]$Detalle) {
    Write-Output "TAREA: $Estado"
    if ($Detalle) { $Detalle | Select-Object -First 30 | ForEach-Object { Write-Output $_ } }
    exit 1
}

# 1. Validaciones previas (sin gastar modelo)
if ($Rama -notmatch '^(feat|fix|chore|docs|test)/[a-z0-9][a-z0-9._-]*$') {
    Stop-Tarea 'RECHAZADA' @("Rama invalida: usa feat|fix|chore|docs|test/nombre-en-minusculas.")
}
$rutaTarea = Join-Path $Raiz $Tarea
if (-not (Test-Path $rutaTarea)) { Stop-Tarea 'RECHAZADA' @("No existe $Tarea.") }
$lineas = @(Get-Content -LiteralPath $rutaTarea -Encoding UTF8)

# El filtro mira lo que la tarea PIDE. Las lineas de rutas y de lo prohibido no cuentan como pedido
# (por ejemplo "screens/auth" es una carpeta de pantallas, y Prohibido lista lo que no se toca).
$lineasDeRutas = '^\s*(Prohibido|Alcance|Archivos nuevos permitidos|Solo lectura|Plan)\s*:'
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
# Capas con logica delicada (dinero, sesion, base): no se dan a Codex ni como alcance.
$capasDelicadas = '^artrider-mobile/src/(services|contexts|components/payment|dev)(/|$)|^artrider-mobile/src/utils/(pricing|earnings)\.ts$|^artrider-mobile/src/app/checkout(/|$)'
$delicadas = @($permitidos | Where-Object { $_ -match $capasDelicadas })
if ($delicadas.Count -gt 0) {
    Stop-Tarea 'RECHAZADA' (@('El alcance incluye capas delicadas (servicios, contextos, pagos, precios o checkout):') + $delicadas)
}

$id = [IO.Path]::GetFileNameWithoutExtension($Tarea)
$destino = Join-Path $Trabajos ($Rama -replace '/', '-')

if ($Simular) {
    Write-Output "SIMULACION OK: tarea $id, rama $Rama, worktree $destino"
    Write-Output "Alcance permitido: $($permitidos -join ', ')"
    Write-Output 'No se creo nada ni se llamo a Codex.'
    exit 0
}

# 2. Worktree desde develop actualizado
Push-Location $Raiz
try {
    cmd /d /c "git fetch origin develop 2>&1" | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo hacer git fetch origin develop.') }
    if (Test-Path $destino) { Stop-Tarea 'RECHAZADA' @("Ya existe $destino. Revisalo o borralo a mano.") }
    New-Item -ItemType Directory -Force $Trabajos | Out-Null
    cmd /d /c "git worktree add -b $Rama `"$destino`" origin/develop 2>&1" | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Tarea 'FALLO' @('No se pudo crear el worktree (la rama ya existe?).') }
} finally { Pop-Location }

Push-Location (Join-Path $destino 'artrider-mobile')
try { cmd /d /c "pnpm.cmd install --frozen-lockfile 2>&1" | Out-Null } finally { Pop-Location }

# 3. Prompt para Codex: reglas + tarea
$prompt = @"
Lee AGENTS.md. Trabajas en la rama $Rama dentro de este worktree. Haz solo la tarea de abajo.
No hagas commit ni push, usa pnpm.cmd, y al terminar corre scripts/verificar.ps1 y escribe resumen.md
(maximo 15 lineas: que cambiaste, que archivos, que comprobaste, que no pudiste hacer).
Si necesitas salir del alcance, detente y dilo en resumen.md.

$($lineas -join "`n")
"@

# 4. Codex con tiempo maximo y sin variables sensibles
$job = Start-Job -ScriptBlock {
    param($dir, $texto)
    Get-ChildItem Env: | Where-Object { $_.Name -match '(?i)KEY|SECRET|TOKEN|PASSWORD|WEBHOOK|SUPABASE|DISCORD|^PW_|DB_URL' } |
        ForEach-Object { Remove-Item -LiteralPath ("Env:" + $_.Name) -ErrorAction SilentlyContinue }
    Set-Location $dir
    $texto | & codex.cmd exec --sandbox workspace-write -c 'shell_environment_policy.inherit=core' -C $dir - 2>&1
} -ArgumentList $destino, $prompt

if (-not (Wait-Job $job -Timeout ($TiempoMaxMin * 60))) {
    Stop-Job $job
    Stop-Tarea 'FALLO' @("Codex supero $TiempoMaxMin minutos y se detuvo. Revisa $destino.")
}
$registro = Join-Path $destino 'codex-registro.txt'
Receive-Job $job | Out-File -LiteralPath $registro -Encoding utf8
Remove-Job $job -Force

# 5. Comprobar que no salio del alcance
Push-Location $destino
try {
    $cambiados = @(git status --porcelain --untracked-files=all | ForEach-Object { ($_ -replace '^\s*\S+\s+', '').Trim('"') -replace '\\', '/' } |
        Where-Object { $_ -and $_ -notmatch '^(resumen\.md|codex-registro\.txt)$' })
} finally { Pop-Location }
$fuera = @($cambiados | Where-Object {
    $ruta = $_
    -not ($permitidos | Where-Object { $ruta -eq $_ -or $ruta.StartsWith("$_/") })
})
if ($fuera.Count -gt 0) {
    Stop-Tarea 'FUERA DE ALCANCE' (@('Codex toco archivos no permitidos (no se unio nada):') + $fuera)
}

# 6. Verificacion y resumen
$verif = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Raiz 'scripts\verificar.ps1') -Raiz $destino 2>&1
$verifOk = ($LASTEXITCODE -eq 0)
$resumen = Join-Path $destino 'resumen.md'
Write-Output "TAREA ${id}: LISTA PARA REVISION | rama $Rama | archivos $($cambiados.Count) | verificar $(if ($verifOk) { 'OK' } else { 'FALLO' })"
Write-Output "Worktree: $destino"
if (-not $verifOk) { $verif | Select-Object -First 25 | ForEach-Object { Write-Output $_ } }
if (Test-Path $resumen) { Get-Content -LiteralPath $resumen -Encoding UTF8 | Select-Object -First 15 | ForEach-Object { Write-Output $_ } }
else { Write-Output 'Codex no dejo resumen.md.' }
exit $(if ($verifOk) { 0 } else { 1 })
