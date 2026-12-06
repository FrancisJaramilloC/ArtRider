# Planificador: convierte un bloque de docs/PLAN.md en fichas pequenas (docs/tareas/) y filas de la cola.
# Uso:  scripts\planificar.ps1 -Bloque B02 -Simular          (muestra fichas y filas; no escribe nada)
#       scripts\planificar.ps1 -Bloque B02                   (escribe las fichas y registra las filas con cola.ps1 -Accion agregar)
#       scripts\planificar.ps1 -Correccion -Id fix-x -Bloque B02 -Alcance <ruta> -Objetivo "..." -Hecho "..." [-Diff 20]
#                                                            (un fallo hallado en el iPhone entra como tarea de correccion)
# Reglas: una tarea es un archivo o muy pocos, diff de hasta 40 lineas, alcance explicito y sin capas delicadas
# (las de tarea-codex.ps1). Lo delicado o de dueno emilio queda como fila "parada" con nota "para emilio".
# Dos tareas nuevas que comparten archivos quedan encadenadas con "Depende de". Una tarea que ya esta en la cola se salta.
# NO inventa relleno: un bloque sin tareas lo dice y no crea nada. No toca las filas existentes de la cola.
# Salida: 0 bien (incluido "bloque sin tareas") | 1 error o tarea invalida | 2 el bloque depende de otro sin cerrar.
param(
    [Parameter(Mandatory = $true)][ValidatePattern('^B\d{2}$')][string]$Bloque,
    [string]$Raiz = '',
    [string]$Cola = '',
    [string]$ScriptCola = '',
    [switch]$Correccion,
    [ValidatePattern('^[a-z0-9][a-z0-9._-]{1,50}$')][string]$Id = '',
    [string]$Alcance = '',
    [string]$Objetivo = '',
    [string]$Hecho = '',
    [ValidateRange(1, 40)][int]$Diff = 20,
    [switch]$IgnorarDependencia,
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = if ($Raiz) { $Raiz } else { Split-Path -Parent $DirectorioScript }
if (-not $Cola) { $Cola = Join-Path $Repo 'docs\COLA.md' }
if (-not $ScriptCola) { $ScriptCola = Join-Path $DirectorioScript 'cola.ps1' }
. (Join-Path $DirectorioScript 'lib\cola-funciones.ps1')
. (Join-Path $DirectorioScript 'lib\revision-funciones.ps1')
. (Join-Path $DirectorioScript 'ciclo\plan-funciones.ps1')
$Utf8 = New-Object Text.UTF8Encoding $false

function Stop-Plan([string]$Mensaje, [int]$Codigo = 1) { Write-Output "PLAN: $Mensaje"; exit $Codigo }

try {
    $capas = @(Get-CapasDelicadas (Join-Path $DirectorioScript 'tarea-codex.ps1'))
    $existentes = if (Test-Path -LiteralPath $Cola) { @(Get-Cola -Ruta $Cola) } else { @() }

    if ($Correccion) {
        if (-not $Id -or -not $Alcance -or -not $Objetivo -or -not $Hecho) { Stop-Plan 'una correccion necesita -Id, -Alcance, -Objetivo y -Hecho.' }
        $tareas = @(@{ id = $Id; dueno = 'codex'; delicado = 'no'; alcance = $Alcance; diff = "$Diff"; objetivo = $Objetivo; hecho = $Hecho; riesgo = 'bajo'; iphone = 'si'; tipo = 'fix' })
        $nombreBloque = "correccion de $Bloque"
    } else {
        $rutaPlan = Join-Path $Repo 'docs\PLAN.md'
        if (-not (Test-Path -LiteralPath $rutaPlan)) { Stop-Plan 'no existe docs\PLAN.md.' }
        $datosBloque = @(Read-BloquesPlan ([IO.File]::ReadAllText($rutaPlan))) | Where-Object { $_.Id -ceq $Bloque }
        if (-not $datosBloque) { Stop-Plan "el bloque $Bloque no esta en docs\PLAN.md." }
        $nombreBloque = $datosBloque.Nombre
        $tareas = @($datosBloque.Tareas)
        if (-not $tareas.Count) { Stop-Plan "$Bloque ($nombreBloque): sin trabajo seguro y pequeno verificado; no se crea nada." 0 }
        # Un bloque que depende de otro (B07 depende de B06) no se planifica hasta que ese otro este cerrado.
        $previos = @([Regex]::Matches("$($datosBloque.DependeDe)", 'B\d{2}') | ForEach-Object { $_.Value })
        foreach ($previo in $previos) {
            $filas = @($existentes | Where-Object { $_.Notas -match "bloque $previo\b" })
            $abiertas = @($filas | Where-Object { $_.Estado -cne 'hecha' })
            if (-not $IgnorarDependencia -and (-not $filas.Count -or $abiertas.Count)) {
                Stop-Plan "$Bloque depende de $previo y ese bloque no esta cerrado en la cola." 2
            }
        }
    }

    # Un bloque de riesgo alto nunca reparte trabajo al ciclo: todo queda "para emilio". Si el bloque no es de riesgo bajo,
    # cada tarea debe declarar su propio riesgo (una tarea sin riesgo no hereda "bajo" por omision).
    $riesgoBloque = if ($Correccion) { 'bajo' } else { "$($datosBloque.Riesgo)" }
    $nuevas = @($tareas | Where-Object { $tid = "$($_.id)"; -not ($existentes | Where-Object { $_.Id -ceq $tid }) })
    $omitidas = $tareas.Count - $nuevas.Count
    $problemas = @()
    foreach ($t in $nuevas) {
        foreach ($m in @(Test-TareaPlan $t $capas)) { $problemas += "$($t.id): $m" }
        if ($riesgoBloque -cne 'bajo' -and -not "$($t.riesgo)") { $problemas += "$($t.id): el bloque es de riesgo $riesgoBloque y la tarea no declara su riesgo" }
    }
    if ($problemas.Count) {
        $problemas | Select-Object -First 12 | ForEach-Object { Write-Output "PLAN: INVALIDA | $_" }
        Stop-Plan 'no se crea nada: hay tareas invalidas.'
    }
    # Las filas sin cerrar de la cola tambien cuentan para encadenar por archivos compartidos.
    $previas = @()
    foreach ($fila in @($existentes | Where-Object { $_.Estado -cne 'hecha' -and $_.Dueno -cne 'emilio' })) {
        $alc = Get-AlcanceFicha (Join-Path $Repo ($fila.Tarea -replace '/', '\'))
        if ($alc) { $previas += [pscustomobject]@{ Id = $fila.Id; Alcance = @($alc) } }
    }
    $nuevas = @(Add-DependenciasPorAlcance $nuevas $previas)
    # Todas las fichas se comprueban antes de escribir la primera: un bloque no queda a medias por una ficha ya existente.
    if (-not $Simular) {
        foreach ($t in $nuevas) {
            if (Test-Path -LiteralPath (Join-Path $Repo "docs\tareas\$($t.id).md")) { Stop-Plan "ya existe docs/tareas/$($t.id).md y la tarea no esta en la cola; no se pisa." }
        }
    }

    $creadas = 0; $paraEmilio = 0
    foreach ($t in $nuevas) {
        $esEmilio = ("$($t.dueno)" -ceq 'emilio' -or "$($t.delicado)" -ceq 'si' -or $riesgoBloque -ceq 'alto')
        $dueno = if ($esEmilio) { 'emilio' } else { "$($t.dueno)" }
        $delicado = if ($esEmilio) { 'si' } else { 'no' }
        $estado = if ($esEmilio) { 'parada' } else { 'pendiente' }
        $tipo = if ($t.tipo) { "$($t.tipo)" } else { 'chore' }
        $rama = Get-RamaTarea $t $tipo
        $archivo = "docs/tareas/$($t.id).md"
        $notas = "bloque $Bloque"
        if ($esEmilio) { $notas += '; para emilio' }
        if ("$($t.depende)") { $notas += '; espera a ' + ("$($t.depende)" -replace '\s+', '') }
        $ficha = New-FichaTexto $t $Bloque
        if ($Simular) {
            Write-Output "SIMULACION: $($t.id) | $dueno | $estado | $rama | $notas"
            Write-Output (($ficha -split "`n" | Where-Object { $_ } | Select-Object -First 7 | ForEach-Object { "    $_" }) -join "`n")
        } else {
            $rutaFicha = Join-Path $Repo ($archivo -replace '/', '\')
            if (Test-Path -LiteralPath $rutaFicha) { Stop-Plan "ya existe $archivo y la tarea no esta en la cola; no se pisa." }
            New-Item -ItemType Directory -Force (Split-Path -Parent $rutaFicha) | Out-Null
            [IO.File]::WriteAllText($rutaFicha, $ficha, $Utf8)
            $r = & powershell -NoProfile -ExecutionPolicy Bypass -File $ScriptCola -Accion agregar -Id $t.id -Ficha $archivo `
                -Dueno $dueno -Delicado $delicado -Estado $estado -Rama $rama -Notas $notas -Ruta $Cola 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                Remove-Item -LiteralPath $rutaFicha -Force -ErrorAction SilentlyContinue
                Stop-Plan "cola.ps1 no pudo agregar '$($t.id)': $($r.Trim())"
            }
        }
        $creadas++
        if ($esEmilio) { $paraEmilio++ }
    }
    $verbo = if ($Simular) { 'se crearian' } else { 'creadas' }
    Write-Output "PLAN: $Bloque ($nombreBloque) | $verbo $creadas | para emilio $paraEmilio | ya en la cola $omitidas"
    exit 0
} catch {
    Write-Output "PLAN: error | $($_.Exception.Message)"
    exit 1
}
