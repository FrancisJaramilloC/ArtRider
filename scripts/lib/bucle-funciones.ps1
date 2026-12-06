# Funciones del bucle de tareas (Codex y, mas adelante, Claude). Solo definiciones; codigo en ASCII (PowerShell 5.1).
# Requiere cargar antes cola-funciones.ps1 y revision-funciones.ps1.
# El motor (Invoke-BucleTareas) no sabe lanzar nada: recibe los pasos como bloques de codigo. Asi las
# decisiones (estados, paradas, limites, avisos) se prueban sin modelos, sin GitHub y sin Discord.
# Ningun paso une a develop: el bucle termina en PR abierto.
$script:MinutosMinimosTarea = 5
$script:MinutosMaximosPorTarea = 30
$script:MaximoFallos = 2
$script:MaximoTareasPorCorrida = 3

function Get-MinutosRestantes([datetime]$Inicio, [int]$MaxMinutos, [datetime]$Ahora) {
    return [int][Math]::Floor($MaxMinutos - ($Ahora - $Inicio).TotalMinutes)
}

function Get-MinutosDeTarea([int]$Restantes) {
    return [Math]::Max(1, [Math]::Min($Restantes, $script:MinutosMaximosPorTarea))
}

# Resultado de tarea-codex.ps1. El limite de uso solo se busca cuando fallo Codex mismo (TAREA: FALLO),
# nunca en la salida de la verificacion: un "429" de un numero de linea no es un limite.
function Resolve-ResultadoTarea([int]$Codigo, [string]$Salida, [string]$Registro = '') {
    if ($Codigo -eq 0) { return 'lista' }
    if ($Salida -match '(?m)^TAREA: FALLO') {
        $sinEstado = (($Salida -split "`n") | Where-Object { $_ -notmatch '^TAREA' }) -join "`n"
        if (Test-LimiteUso "$sinEstado`n$Registro") { return 'limite' }
    }
    if ($Salida -match '(?m)^TAREA: (RECHAZADA|FUERA DE ALCANCE|DIFF EXCEDIDO)') { return 'rechazada' }
    return 'fallo'
}

# Salida de revisar-rama.ps1: 0 LIMPIO | 2 BLOQUEA | 3 limite de uso | otro fallo.
# Un BLOQUEA por secreto en el diff o en la ficha (revisar-rama.ps1 lo dice en su salida) es 'secreto': para el bucle entero.
function Resolve-ResultadoRevision([int]$Codigo, [string]$Salida = '') {
    switch ($Codigo) {
        0 { return 'limpio' }
        2 {
            if ($Salida -match '(?m)^REVISION: SECRETO') { return 'secreto' }
            if ($Salida -match '(?m)^REVISION: BLOQUEA \| sin veredicto') { return 'sinveredicto' }
            return 'bloquea'
        }
        3 { return 'limite' }
        default { return 'fallo' }
    }
}

function Get-NumeroPr([string]$Salida) {
    if ($Salida -match '(?m)^PR: (\d+)\s*$') { return $Matches[1] }
    return ''
}

function Get-TituloCommit([string]$Rama, [string]$Ficha, [string]$Id) {
    $tipo = ($Rama -split '/')[0]
    $objetivo = ''
    # Una plantilla sin rellenar (<...>) no sirve de titulo.
    if ($Ficha -match '(?m)^\s*Objetivo\s*:\s*(.+?)\s*$' -and $Matches[1] -notmatch '<') { $objetivo = ConvertTo-TextoPublico $Matches[1] }
    $objetivo = ($objetivo -replace '[\r\n]+', ' ').Trim()
    $objetivo = (($objetivo -replace '[^\p{L}\p{N} .,:()_-]', '') -replace '\s{2,}', ' ').Trim()
    if ($objetivo.Length -gt 60) { $objetivo = $objetivo.Substring(0, 60).Trim() }
    if (-not $objetivo) { $objetivo = "tarea $Id" }
    return "${tipo}: $objetivo"
}

# Rutas cambiadas respecto de HEAD, versionadas o nuevas. Nada de "add ." ni "add -A": van una por una.
function Get-RutasCambiadas([string]$Raiz) {
    $rutas = @(git -C $Raiz -c core.quotepath=false diff --name-only HEAD)
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer los cambios del worktree.' }
    $nuevas = @(git -C $Raiz -c core.quotepath=false ls-files --others --exclude-standard)
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer los archivos nuevos del worktree.' }
    return @(($rutas + $nuevas) | Where-Object { $_ } | Sort-Object -Unique)
}

# Commit por rutas explicitas. Devuelve el SHA. Lanza si no hay nada, si hay una ruta rara o un archivo sensible.
function Invoke-CommitTarea([string]$Raiz, [string]$Mensaje) {
    $rutas = @(Get-RutasCambiadas $Raiz)
    if (-not $rutas.Count) { throw 'No hay cambios para commitear.' }
    $raras = @($rutas | Where-Object { $_.StartsWith('"') -or $_ -match '(^|/)\.\.?(/|$)' -or [IO.Path]::IsPathRooted($_) })
    if ($raras.Count) { throw 'Hay una ruta no permitida en los cambios.' }
    if (@(Find-ArchivoSensible $rutas).Count) { throw 'Hay un archivo de entorno o de llaves en los cambios.' }
    git -C $Raiz add -- @rutas
    if ($LASTEXITCODE -ne 0) { throw 'git add fallo.' }
    # El mensaje va en un archivo (-F): asi ningun caracter del texto puede convertirse en argumentos de git.
    $archivoMensaje = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($archivoMensaje, $Mensaje + "`n", $script:Utf8SinBom)
        git -C $Raiz commit -q -F $archivoMensaje
        if ($LASTEXITCODE -ne 0) { throw 'git commit fallo.' }
    } finally { [IO.File]::Delete($archivoMensaje) }
    $sha = git -C $Raiz rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer el commit.' }
    return "$sha"
}

function ConvertTo-LiteralPs([string]$Texto) { return "'" + ($Texto -replace "'", "''") + "'" }

# Pasos de cola compartidos por los bucles: toman y actualizan con el candado de la cola.
# Los bloques se crean con [scriptblock]::Create (sin cierre) para que vean las funciones de la cola.
function New-PasosCola([string]$Ruta, [string]$RutaParar, [string]$Dueno, [string]$RaizFichas = '') {
    $r = ConvertTo-LiteralPs $Ruta; $p = ConvertTo-LiteralPs $RutaParar; $d = ConvertTo-LiteralPs $Dueno; $f = ConvertTo-LiteralPs $RaizFichas
    return @{
        Parar      = [scriptblock]::Create("Test-Path -LiteralPath $p")
        Tomar      = [scriptblock]::Create("Invoke-TomarTarea -Ruta $r -Dueno $d -RutaParar $p -RaizFichas $f")
        Actualizar = [scriptblock]::Create("param(`$Id, `$Estado, `$Notas) Set-TareaCola -Ruta $r -Id `$Id -Estado `$Estado -Notas `$Notas")
    }
}

# Una tarea de punta a punta. Nunca lanza: todo error termina en un estado de la cola, no en "en curso".
# Tipos de resultado: pr | fallo | bloquea | limite | parada | tiempo (sin tiempo para seguir; no cuenta como fallo).
# 'limite' y 'parada' (fuera de alcance, rechazo, secreto) detienen el bucle entero a la primera; 'fallo' y 'bloquea' cuentan hasta 2.
function Invoke-UnaTareaBucle($Tarea, [hashtable]$Pasos, [int]$Minutos, [scriptblock]$Restantes = { 999 }) {
    $id = $Tarea.Id
    $listaRevision = $script:EstadosCola[2]
    $r = [pscustomobject]@{ Id = $id; Tipo = 'fallo'; Estado = 'parada'; Nota = ''; Pr = '' }
    function Close-Tarea([string]$Tipo, [string]$Estado, [string]$Nota, [string]$Nivel, [string]$Aviso) {
        $r.Tipo = $Tipo; $r.Estado = $Estado; $r.Nota = $Nota
        try { & $Pasos.Actualizar $id $Estado $Nota | Out-Null } catch { $r.Nota = "$Nota; la cola no se pudo actualizar" }
        try { & $Pasos.Avisar $Aviso $Nivel | Out-Null } catch { }
        return $r
    }
    try {
        $secretos = @(& $Pasos.Ficha $Tarea)
        if ($secretos.Count) { return (Close-Tarea 'parada' 'parada' 'posible secreto en la ficha' 'parada' "Tarea ${id}: posible secreto en la ficha. El bucle se detiene.") }

        $ejecucion = & $Pasos.Ejecutar $Tarea $Minutos
        switch (Resolve-ResultadoTarea ([int]$ejecucion.Codigo) ([string]$ejecucion.Salida) ([string]$ejecucion.Registro)) {
            'limite' { return (Close-Tarea 'limite' 'parada' 'limite de uso de Codex; el worktree sigue ahi' 'parada' "Tarea ${id}: limite de uso de Codex. El bucle se detiene.") }
            'rechazada' { return (Close-Tarea 'parada' 'parada' 'tarea-codex la rechazo o salio de alcance' 'parada' "Tarea ${id}: tarea-codex la rechazo o salio de alcance. El bucle se detiene.") }
            'fallo' { return (Close-Tarea 'fallo' 'parada' 'tarea-codex fallo o la verificacion fallo' 'alerta' "Tarea ${id}: fallo la ejecucion o la verificacion. Parada.") }
        }
        & $Pasos.Actualizar $id $listaRevision 'codex termino; falta revisar' | Out-Null

        & $Pasos.Confirmar $Tarea | Out-Null

        if ((& $Restantes) -lt $script:MinutosMinimosTarea) {
            return (Close-Tarea 'tiempo' $listaRevision 'sin tiempo para revisar' 'alerta' "Tarea ${id}: se acabo el tiempo de la corrida antes de revisar. Queda lista para revision.")
        }
        $revision = & $Pasos.Revisar $Tarea
        switch (Resolve-ResultadoRevision ([int]$revision.Codigo) ([string]$revision.Salida)) {
            'secreto' { return (Close-Tarea 'parada' 'parada' 'posible secreto en el diff; ver informe local' 'parada' "Tarea ${id}: posible secreto en el diff. El bucle se detiene.") }
            'sinveredicto' { return (Close-Tarea 'bloquea' 'parada' 'revision sin veredicto: el revisor no emitio la linea VEREDICTO' 'alerta' "Tarea ${id}: la revision no trajo veredicto (sin veredicto). No se publica.") }
            'bloquea' { return (Close-Tarea 'bloquea' 'parada' 'la revision dio BLOQUEA; ver informe local' 'alerta' "Tarea ${id}: la revision dio BLOQUEA. No se publica.") }
            'limite' { return (Close-Tarea 'limite' $listaRevision 'limite de uso de Claude en la revision' 'parada' "Tarea ${id}: limite de uso de Claude en la revision. El bucle se detiene.") }
            'fallo' { return (Close-Tarea 'fallo' $listaRevision 'la revision fallo; sin publicar' 'alerta' "Tarea ${id}: la revision fallo. Queda lista para revision, sin publicar.") }
        }

        if ((& $Restantes) -lt $script:MinutosMinimosTarea) {
            return (Close-Tarea 'tiempo' $listaRevision 'sin tiempo para publicar' 'alerta' "Tarea ${id}: se acabo el tiempo de la corrida antes de publicar. Revisada, sin PR.")
        }
        $publicacion = & $Pasos.Publicar $Tarea
        $pr = Get-NumeroPr ([string]$publicacion.Salida)
        if ([int]$publicacion.Codigo -ne 0 -or -not $pr) {
            return (Close-Tarea 'fallo' $listaRevision 'la publicacion fallo; revisada y sin PR' 'alerta' "Tarea ${id}: no se pudo publicar. Queda revisada, sin PR.")
        }
        $r.Pr = $pr
        return (Close-Tarea 'pr' 'en PR' "PR #$pr; revisada LIMPIO; sin unir" 'info' "Tarea ${id}: en PR #$pr, revisada LIMPIO. La union la haces tu.")
    } catch {
        return (Close-Tarea 'fallo' 'parada' 'error interno del bucle' 'alerta' "Tarea ${id}: error interno del bucle. Parada.")
    }
}

# Resumen para Discord: maximo 15 lineas, sin rutas, llaves ni diffs.
function New-ResumenBucle([string]$Dueno, $Resultados, [string]$Motivo) {
    $lineas = @("Bucle $Dueno terminado: $(@($Resultados).Count) tarea(s), $(@($Resultados | Where-Object { $_.Tipo -eq 'pr' }).Count) en PR.")
    foreach ($t in @($Resultados) | Select-Object -First 10) {
        $lineas += "- $($t.Id): $($t.Estado)$(if ($t.Pr) { " #$($t.Pr)" })"
    }
    $lineas += "Fin: $Motivo."
    return ($lineas | Select-Object -First 15) -join "`n"
}

# Motor. Devuelve @{ Resultados; Motivo; Codigo } con Codigo 0 normal | 2 fallos | 3 limite.
function Invoke-BucleTareas {
    param(
        [Parameter(Mandatory = $true)][string]$Dueno,
        [Parameter(Mandatory = $true)][ValidateRange(1, 3)][int]$MaxTareas,
        [Parameter(Mandatory = $true)][int]$MaxMinutos,
        [Parameter(Mandatory = $true)][hashtable]$Pasos
    )
    $ahora = if ($Pasos.Ahora) { $Pasos.Ahora } else { { Get-Date } }
    $inicio = & $ahora
    $resultados = @()
    $fallos = 0
    $motivo = 'sin mas tareas pendientes'
    $codigo = 0
    $nivelFin = ''
    $restantes = { Get-MinutosRestantes $inicio $MaxMinutos (& $ahora) }
    try {
    for ($n = 0; $n -lt $MaxTareas; $n++) {
        if (& $Pasos.Parar) { $motivo = 'interruptor PARAR'; break }
        $restan = Get-MinutosRestantes $inicio $MaxMinutos (& $ahora)
        if ($restan -lt $script:MinutosMinimosTarea) { $motivo = 'tiempo maximo de la corrida'; break }
        $tarea = & $Pasos.Tomar
        if (-not $tarea) { break }
        $resultado = Invoke-UnaTareaBucle $tarea $Pasos (Get-MinutosDeTarea $restan) $restantes
        $resultados += $resultado
        if ($resultado.Tipo -eq 'limite') { $motivo = 'limite de uso'; $codigo = 3; break }
        if ($resultado.Tipo -eq 'parada') { $motivo = 'parada de seguridad (fuera de alcance, rechazo o secreto)'; $codigo = 2; $nivelFin = 'parada'; break }
        if ($resultado.Tipo -eq 'tiempo') { $motivo = 'tiempo maximo de la corrida'; break }
        if ($resultado.Tipo -ne 'pr') { $fallos++ }
        if ($fallos -ge $script:MaximoFallos) { $motivo = "$($script:MaximoFallos) fallos"; $codigo = 2; break }
        if ($n -eq $MaxTareas - 1) { $motivo = 'maximo de tareas de la corrida' }
    }
    } catch {
        # Una cola mal formada o bloqueada no debe dejar la corrida nocturna en silencio.
        $motivo = 'error al leer o tomar de la cola'; $codigo = 2
    }
    $nivel = if ($codigo -eq 3 -or $nivelFin -eq 'parada') { 'parada' } elseif ($codigo -eq 2) { 'alerta' } else { 'info' }
    try { & $Pasos.Avisar (New-ResumenBucle $Dueno $resultados $motivo) $nivel | Out-Null } catch { }
    return @{ Resultados = $resultados; Motivo = $motivo; Codigo = $codigo }
}
