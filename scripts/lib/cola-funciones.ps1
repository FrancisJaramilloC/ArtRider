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
    Read-FilasCola (Read-TextoReintento $Ruta).Split("`n")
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

# Windows puede negar un instante el acceso a la cola (antivirus, indexador): la lectura reintenta unas veces.
function Read-TextoReintento([string]$Ruta) {
    for ($intento = 1; ; $intento++) {
        try { return [IO.File]::ReadAllText($Ruta) }
        catch [System.IO.IOException] {
            if ($intento -ge 8) { throw }
            Start-Sleep -Milliseconds (100 * $intento)
        }
    }
}

# Reescribe solo la linea de la tarea; el resto del archivo queda igual. Sustitucion atomica.
function Write-FilaCola([string]$Ruta, $Tarea) {
    $lineas = (Read-TextoReintento $Ruta).Split("`n")
    $fin =if ($lineas[$Tarea.Indice].EndsWith("`r")) { "`r" } else { '' }
    $lineas[$Tarea.Indice] = (Format-FilaCola $Tarea) + $fin
    [IO.File]::WriteAllText("$Ruta.tmp", ($lineas -join "`n"), $script:Utf8SinBom)
    # Windows puede negar un instante el reemplazo (antivirus, indexador): se reintenta unas veces antes de fallar.
    for ($intento = 1; ; $intento++) {
        try { [IO.File]::Replace("$Ruta.tmp", $Ruta, [NullString]::Value); return }
        catch [System.IO.IOException], [System.UnauthorizedAccessException] {
            if ($intento -ge 8) { throw }
            Start-Sleep -Milliseconds (100 * $intento)
        }
    }
}

# Alcance de una ficha: las lineas "Alcance:" y "Archivos nuevos permitidos:", en minusculas y con "/".
# Devuelve $null si la ficha no existe, no tiene "Alcance" o tiene algo que no es una ruta relativa simple
# (plantilla sin rellenar, comillas, comodines, ";", rutas absolutas o ".."): en ese caso cuenta como conflicto.
function Get-AlcanceFicha([string]$RutaFicha) {
    if (-not (Test-Path -LiteralPath $RutaFicha -PathType Leaf)) { return $null }
    $rutas = @()
    $hayAlcance = $false
    foreach ($linea in ([IO.File]::ReadAllText($RutaFicha) -split "`r?`n")) {
        if ($linea -notmatch '^\s*(Alcance|Archivos nuevos permitidos)\s*:\s*(.*)$') { continue }
        if ($Matches[1] -eq 'Alcance') { $hayAlcance = $true }
        foreach ($celda in ($Matches[2] -split ',')) {
            $ruta = ($celda.Trim() -replace '\\', '/').ToLowerInvariant()
            if ($ruta.StartsWith('/')) { return $null }
            $ruta = $ruta.TrimEnd('/')
            if (-not $ruta -or $ruta -match '^(ninguno|ninguna|-)$') { continue }
            # Solo rutas relativas simples: una comilla, un comodin, un ";" o una ruta absoluta no se pueden comparar.
            if ($ruta -notmatch '^[a-z0-9._@+()\[\]-]+(/[a-z0-9._@+()\[\]-]+)*$' -or $ruta -match '(^|/)\.\.?(/|$)') { return $null }
            $rutas += $ruta
        }
    }
    if (-not $hayAlcance -or -not $rutas.Count) { return $null }
    return $rutas
}

# Dos alcances se solapan si una ruta es igual, contiene o esta contenida en la otra (mismo criterio que Test-RutaDelicada).
function Test-AlcancesSeSolapan([string[]]$A, [string[]]$B) {
    foreach ($x in $A) {
        foreach ($y in $B) {
            if ($x -ceq $y -or $x.StartsWith("$y/") -or $y.StartsWith("$x/")) { return $true }
        }
    }
    return $false
}

# Motivo por el que una candidata no puede lanzarse ahora ('' si puede). Compara con las filas activas
# (en curso, lista para revision, en PR) de CUALQUIER dueno: misma rama, o alcance compartido, o una ficha
# que no se puede leer. Una ficha sin alcance legible cuenta como conflicto.
function Get-ConflictoAlcance($Candidata, $Tareas, [string]$RaizFichas) {
    $activos = @($script:EstadosCola[1], $script:EstadosCola[2], $script:EstadosCola[3])
    $mio = Get-AlcanceFicha (Join-Path $RaizFichas $Candidata.Tarea)
    if (-not $mio) { return "la ficha de '$($Candidata.Id)' no tiene un alcance legible" }
    foreach ($otra in $Tareas) {
        if ($otra.Id -ceq $Candidata.Id -or $activos -cnotcontains $otra.Estado) { continue }
        if ($otra.Rama -ceq $Candidata.Rama) { return "la rama es la misma que la de '$($otra.Id)'" }
        $suyo = Get-AlcanceFicha (Join-Path $RaizFichas $otra.Tarea)
        if (-not $suyo) { return "la ficha de '$($otra.Id)' no tiene un alcance legible" }
        if (Test-AlcancesSeSolapan $mio $suyo) { return "el alcance se solapa con el de '$($otra.Id)'" }
    }
    return ''
}

# Primera pendiente del dueno que no choque con una activa. Sin $RaizFichas no se comprueba el alcance.
# La usan la toma real y la simulacion, para que anuncien lo mismo. Siempre termina: cada vuelta descarta un id distinto.
function Select-SiguienteSinConflicto($Tareas, [string]$Dueno, [string[]]$Excluir, [string]$RaizFichas) {
    $descartadas = @($Excluir)
    while ($true) {
        $tarea = Select-Siguiente $Tareas $Dueno $descartadas
        if (-not $tarea) { return }
        if (-not $RaizFichas -or -not (Get-ConflictoAlcance $tarea $Tareas $RaizFichas)) { return $tarea }
        $descartadas += $tarea.Id
    }
}

# Con -RaizFichas, la comprobacion de alcance y la toma ocurren dentro del mismo candado de la cola:
# dos bucles no pueden tomar a la vez dos tareas que tocan los mismos archivos.
function Invoke-TomarTarea {
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][string]$Dueno,
        [Parameter(Mandatory = $true)][string]$RutaParar,
        [string[]]$Excluir = @(),
        [string]$RaizFichas = '',
        [int]$EsperaSeg = 15
    )
    Invoke-ConCandadoCola $Ruta $EsperaSeg {
        if (Test-Path -LiteralPath $RutaParar) { return }
        $todas = @(Get-Cola -Ruta $Ruta)
        $tarea = Select-SiguienteSinConflicto $todas $Dueno $Excluir $RaizFichas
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

# Agrega una fila al final de la tabla, dentro del candado de la cola. Valida con las mismas reglas de lectura
# (id nuevo, ficha en docs/tareas, dueno, estado y rama permitidos) y deja intactas las demas lineas.
function Add-TareaCola {
    param(
        [Parameter(Mandatory = $true)][string]$Ruta,
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][string]$Tarea,
        [Parameter(Mandatory = $true)][string]$Dueno,
        [Parameter(Mandatory = $true)][string]$Delicado,
        [string]$Estado = 'pendiente',
        [Parameter(Mandatory = $true)][string]$Rama,
        [string]$Notas = '',
        [int]$EsperaSeg = 15
    )
    if (@('si', 'no') -cnotcontains $Delicado) { throw "Cola: delicado debe ser 'si' o 'no'." }
    foreach ($campo in @($Id, $Tarea, $Dueno, $Delicado, $Estado, $Rama)) {
        if ($campo -match '[\r\n|]') { throw 'Cola: un campo de la fila trae salto de linea o barra vertical.' }
    }
    if (-not $Estado) { $Estado = 'pendiente' }
    Invoke-ConCandadoCola $Ruta $EsperaSeg {
        $lineas = (Read-TextoReintento $Ruta).Split("`n")
        $filas = @(Read-FilasCola $lineas)
        if (@($filas | Where-Object { $_.Id -ceq $Id }).Count) { throw "Cola: ya existe la tarea '$Id'." }
        $nueva = [pscustomobject]@{ Id = $Id; Tarea = $Tarea; Dueno = $Dueno; Delicado = $Delicado; Estado = $Estado; Rama = $Rama; Notas = (ConvertTo-CeldaCola $Notas) }
        $texto = Format-FilaCola $nueva
        # La fila nueva pasa por el mismo validador que la lectura: una fila rara no entra.
        [void](@(Read-FilasCola @('| id | tarea | dueno | delicado | estado | rama | notas |', '| --- | --- | --- | --- | --- | --- | --- |', $texto)))
        if ($filas.Count) { $pos = $filas[$filas.Count - 1].Indice + 1 }
        else {
            $cabecera = -1
            for ($i = 0; $i -lt $lineas.Count; $i++) { if ($lineas[$i].Trim() -match '^\|\s*id\s*\|') { $cabecera = $i; break } }
            if ($cabecera -lt 0) { throw 'Cola: no se encontro la cabecera de la tabla.' }
            $pos = $cabecera + 2
        }
        $fin = if ($pos -gt 0 -and $lineas[$pos - 1].EndsWith("`r")) { "`r" } else { '' }
        $lista = New-Object 'System.Collections.Generic.List[string]'
        $lista.AddRange([string[]]$lineas)
        $lista.Insert($pos, $texto + $fin)
        [IO.File]::WriteAllText("$Ruta.tmp", ($lista -join "`n"), $script:Utf8SinBom)
        for ($intento = 1; ; $intento++) {
            try { [IO.File]::Replace("$Ruta.tmp", $Ruta, [NullString]::Value); break }
            catch [System.IO.IOException], [System.UnauthorizedAccessException] {
                if ($intento -ge 8) { throw }
                Start-Sleep -Milliseconds (100 * $intento)
            }
        }
    }
}
