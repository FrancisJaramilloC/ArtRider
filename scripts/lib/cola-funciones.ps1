# Funciones de la cola (docs/COLA.md). Solo definiciones: se cargan con ". scripts\lib\cola-funciones.ps1".
# El codigo va en ASCII: Windows PowerShell 5.1 lee mal las tildes en archivos sin BOM.
$script:Utf8SinBom = New-Object Text.UTF8Encoding $false
$script:EstadosCola = @('pendiente', 'en curso', ('lista para revisi' + [char]0x00F3 + 'n'), 'en PR', 'hecha', 'parada')

function ConvertTo-CeldaCola([string]$Texto) {
    return (($Texto -replace '\r?\n', ' ') -replace '\|', '/').Trim()
}

function Format-FilaCola($Tarea) {
    $celdas = @($Tarea.Id, $Tarea.Tarea, $Tarea.Dueno, $Tarea.Delicado, $Tarea.Estado, $Tarea.Rama, $Tarea.Notas)
    return '| ' + ($celdas -join ' | ') + ' |'
}

# Devuelve las filas de la tabla cuya cabecera empieza por "id". Cualquier fila rara detiene todo.
function Read-FilasCola([string[]]$Lineas) {
    $dentro = $false
    $vistos = @{}
    for ($i = 0; $i -lt $Lineas.Count; $i++) {
        $linea = $Lineas[$i].Trim()
        if (-not $linea.StartsWith('|')) { $dentro = $false; continue }
        if (-not $dentro) { if ($linea -match '^\|\s*id\s*\|') { $dentro = $true }; continue }
        if ($linea -match '^\|[\s:|-]+\|$') { continue }
        $celdas = @($linea.Substring(1, $linea.Length - 2).Split('|') | ForEach-Object { $_.Trim() })
        $numero = $i + 1
        if (-not $linea.EndsWith('|') -or $celdas.Count -ne 7) { throw "Cola: la linea $numero no tiene 7 columnas." }
        $id, $tarea, $dueno, $delicado, $estado, $rama, $notas = $celdas
        if ($id -cnotmatch '^[a-z0-9][a-z0-9._-]*$') { throw "Cola: id invalido en la linea $numero." }
        if ($vistos.ContainsKey($id)) { throw "Cola: id repetido '$id'." }
        $vistos[$id] = $true
        if ($tarea -notmatch '^docs/tareas/[A-Za-z0-9][A-Za-z0-9._-]*\.md$') { throw "Cola: la ficha de '$id' debe ser docs/tareas/<nombre>.md." }
        if (@('codex', 'claude', 'emilio') -cnotcontains $dueno) { throw "Cola: duenio desconocido en '$id'." }
        if ($script:EstadosCola -cnotcontains $estado) { throw "Cola: estado desconocido en '$id'." }
        if ($rama -cnotmatch '^(feat|fix|chore|docs|test)/[a-z0-9][a-z0-9._-]*$') { throw "Cola: rama no permitida en '$id'." }
        [pscustomobject]@{
            Id = $id; Tarea = $tarea; Dueno = $dueno; Delicado = $delicado; Estado = $estado
            Rama = $rama; Notas = $notas; Indice = $i
        }
    }
}

function Get-Cola([Parameter(Mandatory = $true)][string]$Ruta) {
    Read-FilasCola ([IO.File]::ReadAllText($Ruta).Split("`n"))
}

# Primera pendiente del duenio. Solo cuenta como no delicada la celda exactamente "no".
function Select-Siguiente($Tareas, [string]$Dueno, [string[]]$Excluir) {
    foreach ($t in $Tareas) {
        if ($t.Estado -ceq 'pendiente' -and $t.Dueno -ceq $Dueno -and $t.Delicado -ceq 'no' -and $Excluir -cnotcontains $t.Id) { return $t }
    }
}

function Get-SiguienteTarea {
    param([Parameter(Mandatory = $true)][string]$Ruta, [Parameter(Mandatory = $true)][string]$Dueno, [string[]]$Excluir = @())
    Select-Siguiente @(Get-Cola -Ruta $Ruta) $Dueno $Excluir
}

# Ejecuta la accion con la cola bloqueada: un solo escritor entre procesos.
function Invoke-ConCandadoCola([string]$Ruta, [int]$EsperaSeg, [scriptblock]$Accion) {
    $limite = (Get-Date).AddSeconds($EsperaSeg)
    $candado = $null
    while (-not $candado) {
        try { $candado = [IO.File]::Open("$Ruta.lock", 'OpenOrCreate', 'ReadWrite', 'None') }
        catch {
            if ((Get-Date) -ge $limite) { throw 'Cola: otro proceso la tiene bloqueada.' }
            Start-Sleep -Milliseconds 100
        }
    }
    try { & $Accion } finally { $candado.Dispose() }
}

# Reescribe solo la linea de la tarea; el resto del archivo queda igual. Sustitucion atomica.
function Write-FilaCola([string]$Ruta, $Tarea) {
    $lineas = [IO.File]::ReadAllText($Ruta).Split("`n")
    $fin = if ($lineas[$Tarea.Indice].EndsWith("`r")) { "`r" } else { '' }
    $lineas[$Tarea.Indice] = (Format-FilaCola $Tarea) + $fin
    [IO.File]::WriteAllText("$Ruta.tmp", ($lineas -join "`n"), $script:Utf8SinBom)
    [IO.File]::Replace("$Ruta.tmp", $Ruta, [NullString]::Value)
}

function Invoke-TomarTarea {
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][string]$Dueno,
        [Parameter(Mandatory = $true)][string]$RutaParar,
        [string[]]$Excluir = @(),
        [int]$EsperaSeg = 15
    )
    Invoke-ConCandadoCola $Ruta $EsperaSeg {
        if (Test-Path -LiteralPath $RutaParar) { return }
        $tarea = Select-Siguiente @(Get-Cola -Ruta $Ruta) $Dueno $Excluir
        if (-not $tarea) { return }
        $tarea.Estado = 'en curso'
        Write-FilaCola $Ruta $tarea
        $tarea
    }
}

function Set-TareaCola {
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][string]$Id,
        [string]$Estado, [string]$Rama, [string]$Notas,
        [int]$EsperaSeg = 15
    )
    if ($Estado -and $script:EstadosCola -cnotcontains $Estado) { throw "Cola: estado desconocido '$Estado'." }
    if ($Rama -and $Rama -cnotmatch '^(feat|fix|chore|docs|test)/[a-z0-9][a-z0-9._-]*$') { throw 'Cola: rama no permitida.' }
    $cambiaNotas = $PSBoundParameters.ContainsKey('Notas')
    Invoke-ConCandadoCola $Ruta $EsperaSeg {
        $tarea = @(Get-Cola -Ruta $Ruta) | Where-Object { $_.Id -ceq $Id }
        if (-not $tarea) { throw "Cola: no existe la tarea '$Id'." }
        if ($Estado) { $tarea.Estado = $Estado }
        if ($Rama) { $tarea.Rama = $Rama }
        if ($cambiaNotas) { $tarea.Notas = ConvertTo-CeldaCola $Notas }
        Write-FilaCola $Ruta $tarea
    }
}

# Una sola corrida por script en el equipo. Devuelve el candado o $null si ya hay otra.
function Enter-CandadoInstancia([Parameter(Mandatory = $true)][string]$Nombre) {
    $mutex = New-Object Threading.Mutex($false, "Global\ArtRider-$Nombre")
    try { $tomado = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $tomado = $true }
    if ($tomado) { return $mutex }
    $mutex.Dispose()
}

function Exit-CandadoInstancia($Candado) {
    if ($Candado) { $Candado.ReleaseMutex(); $Candado.Dispose() }
}
