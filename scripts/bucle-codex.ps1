# Bucle de Codex (nivel 2): toma tareas de docs/COLA.md y las lleva hasta PR abierto. NO UNE NUNCA.
# Uso:  scripts\bucle-codex.ps1 -Simular                    (muestra que haria; no escribe ni llama modelos)
#       scripts\bucle-codex.ps1 [-MaxTareas 3] [-MaxMinutos 120]
# Por tarea: tarea-codex.ps1 -> commit por rutas en el worktree -> revisar-rama.ps1 -> (solo si LIMPIO)
# publicar-rama.ps1 -> cola -> aviso a Discord. Al final, un resumen de maximo 15 lineas.
# Apagado por defecto: nada lo lanza solo. Se detiene con docs/PARAR, a la primera por limite de uso, tarea
# rechazada o fuera de alcance o secreto; con 2 fallos normales o al agotar -MaxMinutos. Una sola instancia a la vez.
# Los pasos corren como procesos hijos: asi sus "exit" y su limpieza de entorno no afectan al bucle.
# Salida: 0 normal | 1 no pudo arrancar | 2 paro por fallos o por parada de seguridad (fuera de alcance, rechazo o secreto) | 3 paro por limite de uso.
param(
    [ValidateRange(1, 3)][int]$MaxTareas = 3,
    [ValidateRange(5, 600)][int]$MaxMinutos = 120,
    [switch]$Unir,
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = Split-Path -Parent $DirectorioScript
. (Join-Path $DirectorioScript 'lib\cola-funciones.ps1')
. (Join-Path $DirectorioScript 'lib\revision-funciones.ps1')
. (Join-Path $DirectorioScript 'lib\bucle-funciones.ps1')
$Trabajos = 'C:\dev\ArtRider-worktrees'
$Cola = Join-Path $Repo 'docs\COLA.md'
$RutaParar = Join-Path $Repo 'docs\PARAR'

if ($Unir) {
    Write-Output 'BUCLE: el bucle no une. La union la hace Emilio con scripts\unir-pr.ps1.'
    exit 1
}

function Invoke-Hijo([string]$Script, [string[]]$Argumentos) {
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $DirectorioScript $Script) @Argumentos 2>&1 | Out-String
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}

function Send-AvisoBucle([string]$Mensaje, [string]$Nivel) {
    $extra = if ($Simular) { @('-Simular') } else { @() }
    $r = Invoke-Hijo 'avisar-discord.ps1' (@('-Mensaje', $Mensaje, '-Nivel', $Nivel) + $extra)
    if ($Simular) { Write-Output $r.Salida.Trim() }
}

if (-not (Test-Path -LiteralPath $Cola)) {
    Write-Output 'BUCLE: no existe docs\COLA.md (copia docs\COLA.plantilla.md).'
    exit 1
}

if ($Simular) {
    Write-Output "SIMULACION del bucle de Codex (max $MaxTareas tarea(s), $MaxMinutos min). No se escribe nada ni se llama a modelos."
    Write-Output "Interruptor PARAR: $(if (Test-Path -LiteralPath $RutaParar) { 'ACTIVO, no se tomaria nada' } else { 'apagado' })"
    $vistas = @()
    for ($i = 0; $i -lt $MaxTareas; $i++) {
        $t = Get-SiguienteTarea -Ruta $Cola -Dueno codex -Excluir $vistas
        if (-not $t) { break }
        $vistas += $t.Id
        Write-Output "Tomaria: $($t.Id) | $($t.Tarea) | rama $($t.Rama)"
        if ($i -eq 0) {
            $v = Invoke-Hijo 'tarea-codex.ps1' @('-Tarea', $t.Tarea, '-Rama', $t.Rama, '-Simular')
            ($v.Salida -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 4) | ForEach-Object { Write-Output "  tarea-codex: $_" }
        }
    }
    if (-not $vistas.Count) { Write-Output 'Sin tareas de Codex pendientes y no delicadas.' }
    Write-Output 'Despues de cada tarea: commit por rutas, revisar-rama (Opus) y, si es LIMPIO, publicar-rama. Sin union.'
    Send-AvisoBucle 'Simulacion del bucle de Codex: no se envia nada.' 'info'
    exit 0
}

$candado = Enter-CandadoInstancia 'bucle-codex'
if (-not $candado) { Write-Output 'BUCLE: ya hay otro bucle de Codex en marcha.'; exit 0 }
try {
    function Get-Worktree($Tarea) { Join-Path $Trabajos ($Tarea.Rama -replace '/', '-') }
    function Get-Ficha($Tarea) { Join-Path $Repo $Tarea.Tarea }

    $pasos = New-PasosCola $Cola $RutaParar 'codex' $Repo
    $pasos.Ficha = { param($t) Find-SecretoEnTexto ([IO.File]::ReadAllText((Get-Ficha $t))) }
    $pasos.Ejecutar = {
        param($t, $minutos)
        $h = Invoke-Hijo 'tarea-codex.ps1' @('-Tarea', $t.Tarea, '-Rama', $t.Rama, '-TiempoMaxMin', "$minutos")
        $registro = "$(Get-Worktree $t).log"
        $cola = if (Test-Path -LiteralPath $registro) { (Get-Content -LiteralPath $registro -Tail 40 -ErrorAction SilentlyContinue) -join "`n" } else { '' }
        @{ Codigo = $h.Codigo; Salida = $h.Salida; Registro = $cola }
    }
    $pasos.Confirmar = {
        param($t)
        $titulo = Get-TituloCommit $t.Rama ([IO.File]::ReadAllText((Get-Ficha $t))) $t.Id
        Invoke-CommitTarea (Get-Worktree $t) $titulo
    }
    $pasos.Revisar = {
        param($t)
        Invoke-Hijo 'revisar-rama.ps1' @('-Rama', $t.Rama, '-Autor', 'codex', '-Raiz', (Get-Worktree $t), '-Tarea', (Get-Ficha $t))
    }
    $pasos.Publicar = {
        param($t)
        Invoke-Hijo 'publicar-rama.ps1' @('-Rama', $t.Rama, '-Raiz', (Get-Worktree $t))
    }
    $pasos.Avisar = { param($mensaje, $nivel) Send-AvisoBucle $mensaje $nivel }

    $fin = Invoke-BucleTareas -Dueno 'codex' -MaxTareas $MaxTareas -MaxMinutos $MaxMinutos -Pasos $pasos
    Write-Output (New-ResumenBucle 'codex' $fin.Resultados $fin.Motivo)
    exit $fin.Codigo
} finally {
    Exit-CandadoInstancia $candado
}
