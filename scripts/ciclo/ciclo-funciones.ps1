# Funciones del ciclo continuo (estado, topes, condiciones de union, latido, consumo). Solo definiciones; codigo en ASCII.
# Requiere cargar antes scripts\lib\cola-funciones.ps1, scripts\lib\revision-funciones.ps1 y scripts\ciclo\plan-funciones.ps1 (Get-CampoFicha).
# Nada aqui llama a modelos, a GitHub ni a Discord: todo se prueba con datos de ejemplo (scripts\pruebas\probar-ciclo.ps1).
$script:EsperasLimiteMin = @(30, 60, 120, 300)
$script:MaximoLatidoMin = 10

# --- Estado local (docs\informes-locales\ciclo-estado.json, ignorado por git) ---
function New-EstadoCiclo {
    return [pscustomobject]@{
        Version = 1; ReanudarCodex = ''; ReanudarClaude = ''; FallosLimiteCodex = 0; FallosLimiteClaude = 0
        FechaUnidos = ''; UnidosHoy = 0; FallosSeguidos = 0; Parada = ''
        BloquesPlanificados = @(); BloquesAnunciados = @(); UltimoDevelopSano = ''
    }
}

# Lee el estado; lo que falte se completa con valores por omision. Un archivo ilegible se trata como parada (no se adivina).
function Read-EstadoCiclo([string]$Ruta) {
    $estado = New-EstadoCiclo
    if (-not (Test-Path -LiteralPath $Ruta)) { return $estado }
    try { $leido = [IO.File]::ReadAllText($Ruta) | ConvertFrom-Json } catch { $estado.Parada = 'el archivo de estado del ciclo es ilegible'; return $estado }
    foreach ($p in $estado.PSObject.Properties.Name) {
        if ($null -ne $leido.PSObject.Properties[$p]) { $estado.$p = $leido.$p }
    }
    $estado.BloquesPlanificados = @($estado.BloquesPlanificados)
    $estado.BloquesAnunciados = @($estado.BloquesAnunciados)
    return $estado
}

function Save-EstadoCiclo([string]$Ruta, $Estado) {
    $carpeta = Split-Path -Parent $Ruta
    if (-not (Test-Path -LiteralPath $carpeta)) { New-Item -ItemType Directory -Force $carpeta | Out-Null }
    [IO.File]::WriteAllText("$Ruta.tmp", ($Estado | ConvertTo-Json -Depth 4), $script:Utf8SinBom)
    Move-Item -LiteralPath "$Ruta.tmp" -Destination $Ruta -Force
}

# --- Limites de uso: 30, 60, 120 y 300 minutos como maximo, segun cuantos limites seguidos ---
function Get-EsperaLimiteMin([int]$FallosDeLimite) {
    $i = [Math]::Min([Math]::Max($FallosDeLimite - 1, 0), $script:EsperasLimiteMin.Count - 1)
    return $script:EsperasLimiteMin[$i]
}

function Test-SigueEnLimite([string]$Reanudar, [datetime]$Ahora) {
    if (-not $Reanudar) { return $false }
    $hora = [datetime]::MinValue
    if (-not [datetime]::TryParse($Reanudar, [ref]$hora)) { return $true }
    return ($Ahora -lt $hora)
}

# El contador de uniones es por dia: otro dia, vuelve a cero.
function Update-ContadorDia($Estado, [datetime]$Ahora) {
    $hoy = $Ahora.ToString('yyyy-MM-dd')
    if ($Estado.FechaUnidos -cne $hoy) { $Estado.FechaUnidos = $hoy; $Estado.UnidosHoy = 0 }
}

# --- Cola: bloques y dependencias ---
function Get-BloqueDeFila($Fila) {
    if ("$($Fila.Notas)" -match 'bloque (B\d{2})') { return $Matches[1] }
    return ''
}

# Ids de filas pendientes que no se pueden tomar todavia porque una dependencia (campo "Depende de" de la ficha) no esta hecha.
function Get-IdsNoElegibles($Filas, [string]$RaizFichas) {
    $estadoDe = @{}
    foreach ($f in $Filas) { $estadoDe[$f.Id] = $f.Estado }
    $bloqueados = @()
    foreach ($f in $Filas) {
        if ($f.Estado -cne 'pendiente') { continue }
        $ruta = Join-Path $RaizFichas ($f.Tarea -replace '/', '\')
        if (-not (Test-Path -LiteralPath $ruta)) { $bloqueados += $f.Id; continue }
        $deps = @((Get-CampoFicha ([IO.File]::ReadAllText($ruta)) 'Depende de') -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^(-|ninguna?)$' })
        foreach ($d in $deps) { if (-not $estadoDe.ContainsKey($d) -or $estadoDe[$d] -cne 'hecha') { $bloqueados += $f.Id; break } }
    }
    return $bloqueados
}

# Un bloque esta cerrado cuando tiene filas y todas estan hechas.
function Test-BloqueCerrado($Filas, [string]$Bloque) {
    $propias = @($Filas | Where-Object { (Get-BloqueDeFila $_) -ceq $Bloque })
    return ($propias.Count -gt 0 -and @($propias | Where-Object { $_.Estado -cne 'hecha' }).Count -eq 0)
}

# --- Condiciones de union ---
# Lo que nunca se une solo, por mucho que el revisor diga LIMPIO.
function Test-ArchivoNoUnible([string]$Ruta, [string[]]$Capas) {
    $r = ($Ruta -replace '\\', '/')
    # Lo que dirige al propio ciclo (scripts, plan, fichas, cola, propuestas) y la configuracion de compilacion/despliegue nunca se une solo.
    if ($r -match '(?i)^(scripts|\.claude|\.codex|\.github|supabase|art-rider|docs/sql|docs/flujo-automatico|docs/tareas|docs/propuestas)/') { return $true }
    if ($r -match '(?i)^docs/(PLAN|DECISIONES|COLA|COLA\.plantilla|ESTADO|AUTOMATIZACION|PLAN_[^/]+)\.md$') { return $true }
    if ($r -match '(?i)(^|/)(package\.json|pnpm-lock\.yaml|package-lock\.json|yarn\.lock|\.npmrc|CLAUDE\.md|AGENTS\.md|eas\.json|app\.json|app\.config\.[a-z]+|babel\.config\.[a-z]+|metro\.config\.[a-z]+|tsconfig[^/]*\.json|eslint[^/]*|\.eslint[^/]*|jest\.config\.[a-z]+|playwright\.config\.[a-z]+|\.gitignore|\.gitattributes|\.editorconfig)$' -or $r -match '(?i)(^|/)(\.husky|patches)/') { return $true }
    if ($r -match '(?i)(^|/)\.env(\.|$)|\.sql$') { return $true }
    return [bool](Test-RutaDelicada $r $Capas)
}

# Cada archivo del PR debe estar dentro de las rutas de "Alcance" de la ficha (minusculas, sin barra final). Sin alcance legible: no.
function Test-ArchivosEnAlcance([string[]]$Archivos, $Alcance) {
    $alc = @($Alcance | Where-Object { $_ })
    if (-not $alc.Count -or -not @($Archivos).Count) { return $false }
    foreach ($a in $Archivos) {
        $r = ($a -replace '\\', '/').ToLowerInvariant().TrimEnd('/')
        $dentro = $false
        foreach ($p in $alc) { if ($r -ceq $p -or $r.StartsWith($p + '/')) { $dentro = $true; break } }
        if (-not $dentro) { return $false }
    }
    return $true
}

# Valor de la linea "Revisor:" del informe local ('' si no esta).
function Get-RevisorInforme([string]$Texto) {
    if ($Texto -match '(?m)^Revisor:[ \t]*(\S.*?)[ \t]*$') { return $Matches[1] }
    return ''
}

# Motivo por el que un PR ya no vale justo antes de unir ('' si sigue siendo el evaluado): abierto, base develop, misma cabeza y worktree en ese SHA.
function Get-MotivoPrCambiado($Vivo, [string]$ShaEvaluado, [string]$HeadLocal) {
    if (-not $ShaEvaluado) { return 'no hay SHA evaluado' }
    if (-not $Vivo -or "$($Vivo.state)" -cne 'OPEN' -or "$($Vivo.baseRefName)" -cne 'develop' -or "$($Vivo.headRefOid)" -cne $ShaEvaluado) { return 'el PR cambio despues de evaluarlo' }
    if ($HeadLocal -cne $ShaEvaluado) { return 'el worktree ya no esta en el commit evaluado' }
    return ''
}

# Entre los PR abiertos de una rama, el unico valido: del mismo repositorio, base develop y cabeza igual al SHA evaluado.
function Select-PrPropio($Prs, [string]$Sha) {
    if (-not $Sha) { return $null }
    return (@($Prs | Where-Object { $_ -and -not $_.isCrossRepository -and $_.baseRefName -ceq 'develop' -and $_.headRefOid -ceq $Sha }) | Select-Object -First 1)
}

# El informe local vale solo si su ultima linea es LIMPIO y su "Commit:" es el SHA exacto que se va a unir.
function Test-InformeLimpioDelCommit([string]$Texto, [string]$Sha) {
    if (-not $Texto -or -not $Sha) { return $false }
    $ultima = ($Texto.Trim() -split "`n")[-1].Trim()
    if ($ultima -cne 'VEREDICTO: LIMPIO') { return $false }
    return (($Texto -match '(?m)^Commit:\s*([0-9a-f]{40})\s*$') -and ($Matches[1] -ceq $Sha))
}

# $C: Unir, Parar, PrCoincide, VeredictoLimpio (informe LIMPIO del commit exacto), VerificarOk, Dueno, Delicado, Riesgo, Archivos, DiffLineas, LimiteDiff, Secreto,
# DevelopSano, UnidosHoy, MaxUnidosDia, UnidosCorrida, MaxUnidosCorrida, Capas. Devuelve Ok y la lista de motivos que lo impiden.
function Test-CondicionesUnion($C) {
    $m = @()
    if (-not $C.Unir) { $m += 'la bandera de union esta apagada' }
    if (-not $C.PrCoincide) { $m += 'el PR no existe, viene de un fork o no coincide con el commit local' }
    if ($C.Parar) { $m += 'existe PARAR' }
    if (-not $C.VeredictoLimpio) { $m += 'el revisor no dio VEREDICTO: LIMPIO' }
    if (-not $C.VerificarOk) { $m += 'verificar.ps1 no esta en verde' }
    if ("$($C.Dueno)" -cne 'codex') { $m += 'la union automatica es solo para tareas de codex' }
    if ("$($C.Delicado)" -cne 'no' -or "$($C.DelicadoFicha)" -cne 'no') { $m += 'la tarea es delicada, o la cola y la ficha no dicen ambas "no"' }
    if (-not "$($C.Revisor)".Trim() -or "$($C.Revisor)".Trim() -ieq "$($C.Dueno)") { $m += 'el revisor del informe falta o es el mismo que el dueno' }
    if ("$($C.Riesgo)" -cne 'bajo') { $m += "el riesgo es '$($C.Riesgo)', no bajo" }
    $archivos = @($C.Archivos)
    if (-not $archivos.Count) { $m += 'el PR no tiene archivos' }
    foreach ($a in $archivos) { if (Test-ArchivoNoUnible $a @($C.Capas)) { $m += "toca un archivo que no se une solo: $a"; break } }
    if ([int]$C.LimiteDiff -le 0) { $m += 'la ficha no fija el limite de diff' }
    elseif ([int]$C.DiffLineas -gt [int]$C.LimiteDiff) { $m += "el diff ($($C.DiffLineas) lineas) pasa el limite de la ficha ($($C.LimiteDiff))" }
    if (-not (Test-ArchivosEnAlcance $archivos $C.Alcance)) { $m += 'hay archivos fuera del Alcance de la ficha (o la ficha no lo declara)' }
    if (-not @($C.Capas).Count) { $m += 'no se pudo leer la lista de capas delicadas' }
    if ($C.Secreto) { $m += 'hay un posible secreto' }
    if (-not $C.DevelopSano) { $m += 'develop no esta sano' }
    if ([int]$C.UnidosHoy -ge [int]$C.MaxUnidosDia) { $m += 'tope de uniones del dia' }
    if ([int]$C.UnidosCorrida -ge [int]$C.MaxUnidosCorrida) { $m += 'tope de uniones de la corrida' }
    return [pscustomobject]@{ Ok = ($m.Count -eq 0); Motivos = $m }
}

# Suma de lineas agregadas y quitadas de la salida de "git diff --numstat" (los binarios cuentan como todo el limite).
function Get-LineasDiff([string[]]$Numstat, [int]$LimiteBinario = 9999) {
    $total = 0
    foreach ($l in $Numstat) {
        if ($l -match '^(\d+)\s+(\d+)\s') { $total += [int]$Matches[1] + [int]$Matches[2] }
        elseif ($l -match '^-\s+-\s') { $total += $LimiteBinario }
    }
    return $total
}

function Get-LimiteDiffFicha([string]$Ficha) {
    $v = 0
    if ([int]::TryParse((Get-CampoFicha $Ficha 'Limite de diff'), [ref]$v)) { return $v }
    return 0
}

# --- Latido y reanudacion segura ---
function Write-Latido([string]$Ruta, [int]$ProcesoId, [string]$Tarea, [string]$Paso, [datetime]$Ahora) {
    $carpeta = Split-Path -Parent $Ruta
    if (-not (Test-Path -LiteralPath $carpeta)) { New-Item -ItemType Directory -Force $carpeta | Out-Null }
    $datos = [pscustomobject]@{ Pid = $ProcesoId; Hora = $Ahora.ToString('s'); Tarea = $Tarea; Paso = $Paso }
    [IO.File]::WriteAllText($Ruta, ($datos | ConvertTo-Json -Compress), $script:Utf8SinBom)
}

function Read-Latido([string]$Ruta) {
    if (-not (Test-Path -LiteralPath $Ruta)) { return $null }
    try { return [IO.File]::ReadAllText($Ruta) | ConvertFrom-Json } catch { return $null }
}

# Filas de codex "en curso" sin un ciclo vivo detras: el PC se suspendio o se reinicio. Nunca se reintentan solas.
# $ProcesoVivo es un bloque que recibe un PID y dice si ese proceso existe.
function Find-FilasHuerfanas($Filas, $Latido, [datetime]$Ahora, [scriptblock]$ProcesoVivo) {
    $vivo = $false
    if ($Latido) {
        $hora = [datetime]::MinValue
        $reciente = [datetime]::TryParse("$($Latido.Hora)", [ref]$hora) -and (($Ahora - $hora).TotalMinutes -le $script:MaximoLatidoMin)
        $vivo = ($reciente -and [bool](& $ProcesoVivo ([int]$Latido.Pid)))
    }
    if ($vivo) { return @() }
    return @($Filas | Where-Object { $_.Estado -ceq 'en curso' -and $_.Dueno -ceq 'codex' })
}

# --- Consumo ---
# Ultimo "tokens used" de un registro de Codex (separadores de miles fuera). 0 si no aparece.
function Get-TokensCodexLog([string]$Texto) {
    $ult = [Regex]::Matches($Texto, '(?i)tokens used\D{0,20}(\d[\d.,]*)')
    if (-not $ult.Count) { return 0 }
    $digitos = ($ult[$ult.Count - 1].Groups[1].Value -replace '[^\d]', '')
    $n = 0L
    if ([long]::TryParse($digitos, [ref]$n)) { return $n }
    return 0
}

function Add-ConsumoCiclo([string]$Ruta, [string]$Tarea, [string]$Dueno, [string]$Fase, [long]$Entrada, [long]$Salida, [double]$Minutos, [datetime]$Ahora) {
    $carpeta = Split-Path -Parent $Ruta
    if (-not (Test-Path -LiteralPath $carpeta)) { New-Item -ItemType Directory -Force $carpeta | Out-Null }
    if (-not (Test-Path -LiteralPath $Ruta)) { [IO.File]::WriteAllText($Ruta, "hora,tarea,dueno,fase,entrada,salida,minutos`r`n", $script:Utf8SinBom) }
    $linea = '{0},{1},{2},{3},{4},{5},{6}' -f $Ahora.ToString('s'), ($Tarea -replace '[^\w.-]', '_'), $Dueno, $Fase, $Entrada, $Salida, ([Math]::Round($Minutos, 1).ToString([Globalization.CultureInfo]::InvariantCulture))
    [IO.File]::AppendAllText($Ruta, $linea + "`r`n", $script:Utf8SinBom)
}

# Totales por dueno de un CSV de consumo: texto de una linea por dueno.
function Get-ResumenConsumo([string]$Ruta) {
    if (-not (Test-Path -LiteralPath $Ruta)) { return @() }
    $filas = @(Import-Csv -LiteralPath $Ruta)
    return @($filas | Group-Object dueno | ForEach-Object {
        $e = ($_.Group | ForEach-Object { [long]$_.entrada } | Measure-Object -Sum).Sum
        $s = ($_.Group | ForEach-Object { [long]$_.salida } | Measure-Object -Sum).Sum
        "$($_.Name): entrada $e, salida $s, $($_.Count) paso(s)"
    })
}
