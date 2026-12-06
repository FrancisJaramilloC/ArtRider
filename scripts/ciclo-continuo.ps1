# Ciclo continuo de desarrollo: toma tareas de la cola, las ejecuta, las revisa de forma cruzada y las deja como PR abierto y revisado.
# ESTA VERSION NO UNE NADA: Emilio une cada PR con scripts\unir-pr.ps1. La union automatica esta pendiente de revision en otra rama.
# Apagado por defecto: nada lo lanza solo (ver docs/propuestas/ciclo-continuo.md).
# Uso:  scripts\ciclo-continuo.ps1 -Simular                 (muestra que haria; no escribe, no llama modelos)
#       scripts\ciclo-continuo.ps1                          (corrida real; requiere docs\informes-locales\CICLO-ACTIVO)
# El archivo docs\informes-locales\CICLO-ACTIVO lo crea y lo borra solo Emilio (activar-ciclo.ps1 / desactivar-ciclo.ps1): sin el, el ciclo
# no arranca, y si se borra con el ciclo en marcha, termina la tarea en curso y se detiene.
# Frenos: docs\PARAR, parada guardada en el estado, 3 fallos seguidos, tope de PR esperando a Emilio, secreto, tarea rechazada o fuera
# de alcance. Una sola instancia; no corre junto al bucle de Codex.
# Salida: 0 normal | 1 no pudo arrancar | 2 parada de seguridad | 3 apagado (falta CICLO-ACTIVO).
param(
    [ValidateRange(0, 100000)][int]$MaxMinutos = 0,
    [ValidateRange(0, 1000)][int]$MaxTareas = 0,
    [ValidateRange(2, 10)][int]$MaxFallosSeguidos = 3,
    [ValidateRange(1, 10)][int]$MaxListasRevision = 3,
    [ValidateRange(1, 240)][int]$EsperaSinTrabajoMin = 20,
    [string]$Raiz = '',
    [string]$Cola = '',
    [string]$Trabajos = 'C:\dev\ArtRider-worktrees',
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = if ($Raiz) { $Raiz } else { Split-Path -Parent $DirectorioScript }
if (-not $Cola) { $Cola = Join-Path $Repo 'docs\COLA.md' }
foreach ($f in 'lib\cola-funciones.ps1', 'lib\revision-funciones.ps1', 'lib\bucle-funciones.ps1', 'ciclo\plan-funciones.ps1', 'ciclo\ciclo-funciones.ps1', 'ciclo\ciclo-bucle.ps1', 'ciclo\ciclo-pasos.ps1') {
    . (Join-Path $DirectorioScript $f)
}
$Locales = Join-Path $Repo 'docs\informes-locales'
$script:Ctx = @{
    Repo = $Repo; Scripts = $DirectorioScript; Trabajos = $Trabajos; Cola = $Cola; Simular = [bool]$Simular
    RutaParar = Join-Path $Repo 'docs\PARAR'; RutaActivo = Join-Path $Locales 'CICLO-ACTIVO'; RutaConsumo = Join-Path $Locales 'consumo-ciclo.csv'
    Inicio = Get-Date; UltimoPaso = Get-Date
}
$RutaEstado = Join-Path $Locales 'ciclo-estado.json'
$RutaLatido = Join-Path $Locales 'ciclo-latido.json'

if (-not (Test-Path -LiteralPath $Cola)) { Write-Output 'CICLO: no existe docs\COLA.md (copia docs\COLA.plantilla.md).'; exit 1 }

if ($Simular) {
    $estado = Read-EstadoCiclo $RutaEstado
    $filas = @(Get-Cola -Ruta $Cola)
    Write-Output "SIMULACION del ciclo continuo (version sin union automatica). No se escribe nada y no se llama a modelos ni a GitHub."
    Write-Output "Bandera CICLO-ACTIVO: $(if (Test-Path -LiteralPath $script:Ctx.RutaActivo) { 'puesta' } else { 'ausente (una corrida real no arrancaria)' }) | PARAR: $(if (Test-Path -LiteralPath $script:Ctx.RutaParar) { 'ACTIVO' } else { 'apagado' })"
    Write-Output "Topes: parada a los $MaxFallosSeguidos fallos seguidos; si hay $MaxListasRevision PR esperando a Emilio, el ciclo espera."
    Write-Output "Estado guardado: parada '$($estado.Parada)' | Codex en limite hasta '$($estado.ReanudarCodex)' | Claude hasta '$($estado.ReanudarClaude)'"
    Write-Output "Cola: $(@($filas | Group-Object Dueno, Estado | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join '; ')"
    $bloqueados = @(Get-IdsNoElegibles $filas $Repo)
    $siguiente = $filas | Where-Object { $_.Estado -ceq 'pendiente' -and $_.Dueno -ceq 'codex' -and $_.Delicado -ceq 'no' -and $bloqueados -cnotcontains $_.Id } | Select-Object -First 1
    Write-Output "Siguiente tarea de Codex: $(if ($siguiente) { "$($siguiente.Id) (rama $($siguiente.Rama))" } else { 'ninguna elegible' }) | esperan una dependencia: $($bloqueados.Count)"
    $enPr = @($filas | Where-Object { $_.Estado -ceq 'en PR' })
    Write-Output "PR esperando union: $($enPr.Count) | listas para revisar: $(@($filas | Where-Object { $_.Estado -ceq $script:EstadosCola[2] }).Count)"
    $bloquesPlan = @(Read-BloquesPlan ([IO.File]::ReadAllText((Join-Path $Repo 'docs\PLAN.md'))))
    $porPlan = @()
    foreach ($b in $bloquesPlan) {
        if (@($b.Tareas).Count -and $estado.BloquesPlanificados -cnotcontains $b.Id -and -not @($filas | Where-Object { (Get-BloqueDeFila $_) -ceq $b.Id }).Count) { $porPlan += $b.Id }
    }
    Write-Output "Bloques con tareas por planificar: $(if ($porPlan.Count) { $porPlan -join ', ' } else { 'ninguno' })"
    Write-Output 'Cada vuelta: revision pendiente -> tarea nueva (tarea-codex, commit, revisar-rama, publicar-rama) -> planificar -> esperar. Nunca une.'
    Send-AvisoCiclo 'Simulacion del ciclo continuo: no se envia nada.' 'info'
    exit 0
}

if (-not (Test-CicloActivo)) { Write-Output 'CICLO: apagado. Lo activa Emilio con scripts\activar-ciclo.ps1 (crea docs\informes-locales\CICLO-ACTIVO).'; exit 3 }

# Una sola instancia, y mientras corra el ciclo el bucle de Codex no puede arrancar (ambos comparten la cola y los worktrees).
$candado = Enter-CandadoInstancia 'ciclo-continuo'
if (-not $candado) { Write-Output 'CICLO: ya hay otro ciclo en marcha.'; exit 0 }
$candadoBucle = Enter-CandadoInstancia 'bucle-codex'
if (-not $candadoBucle) { Exit-CandadoInstancia $candado; Write-Output 'CICLO: el bucle de Codex esta en marcha; no se arranca el ciclo.'; exit 0 }
try {
    $parametros = @{
        RutaEstado = $RutaEstado; RaizFichas = $Repo
        MaxFallosSeguidos = $MaxFallosSeguidos; MaxMinutos = $MaxMinutos; MaxTareas = $MaxTareas; EsperaSinTrabajoSeg = ($EsperaSinTrabajoMin * 60)
        MaxListasRevision = $MaxListasRevision
    }
    $pasos = @{
        Ahora = { Get-Date }
        Dormir = { param($s) Wait-Ciclo $s }
        Parar = { Test-Path -LiteralPath $script:Ctx.RutaParar }
        Activo = { Test-CicloActivo }
        Filas = { @(Get-Cola -Ruta $script:Ctx.Cola) }
        Tomar = { param($excluir) Invoke-TomarTarea -Ruta $script:Ctx.Cola -Dueno 'codex' -RutaParar $script:Ctx.RutaParar -Excluir @($excluir) -RaizFichas $script:Ctx.Repo }
        Ejecutar = { param($t) Step-EjecutarCodex $t }
        Retomar = { param($f) Step-RetomarRevision $f }
        Actualizar = { param($id, $estado, $notas) Set-TareaCola -Ruta $script:Ctx.Cola -Id $id -Estado $estado -Notas $notas }
        Planificar = { param($e) Step-Planificar $e }
        Detalle = { param($id, $texto) Write-DetalleCiclo $id $texto }
        Avisar = { param($m, $n) Send-AvisoCiclo $m $n }
        Consumo = { param($t, $r, $fase) Step-RegistrarConsumo $t $r $fase }
        Latido = { param($t, $p) Write-Latido $RutaLatido $PID $t $p (Get-Date) }
        LeerLatido = { Read-Latido $RutaLatido }
        ProcesoVivo = { param($p) [bool](Get-Process -Id $p -ErrorAction SilentlyContinue) }
    }
    Write-Latido $RutaLatido $PID '' 'inicio' (Get-Date)
    Send-AvisoCiclo "Ciclo continuo en marcha (sin union automatica: los PR los une Emilio)." 'info'
    $fin = Invoke-CicloContinuo $parametros $pasos
    $consumo = @(Get-ResumenConsumo $script:Ctx.RutaConsumo) -join '; '
    $nivel = if ($fin.Codigo -ne 0) { 'parada' } else { 'info' }
    Send-AvisoCiclo "Ciclo continuo terminado: $($fin.Motivo). Tareas $(@($fin.Resultados).Count). Consumo acumulado: $consumo" $nivel
    Write-Output "CICLO: terminado | $($fin.Motivo) | tareas $(@($fin.Resultados).Count)"
    exit $fin.Codigo
} finally {
    Remove-Item -LiteralPath $RutaLatido -Force -ErrorAction SilentlyContinue
    Exit-CandadoInstancia $candadoBucle
    Exit-CandadoInstancia $candado
}
