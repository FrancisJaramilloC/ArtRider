# Funciones del ciclo continuo (estado, limites de uso, dependencias, latido, consumo). Sin vias de union. Solo definiciones; codigo en ASCII.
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

# El contador del dia (reservado para la union automatica, que no esta en esta version): otro dia, vuelve a cero.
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

# Un bloque esta listo para Emilio cuando tiene filas y todas estan en PR o hechas (nada pendiente, en curso ni por revisar).
function Test-BloquePrListo($Filas, [string]$Bloque) {
    $propias = @($Filas | Where-Object { (Get-BloqueDeFila $_) -ceq $Bloque })
    return ($propias.Count -gt 0 -and @($propias | Where-Object { $_.Estado -cne 'hecha' -and $_.Estado -cne 'en PR' }).Count -eq 0)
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
