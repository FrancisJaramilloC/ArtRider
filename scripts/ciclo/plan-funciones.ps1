# Funciones del planificador (docs/PLAN.md -> fichas en docs/tareas/ + filas de la cola). Solo definiciones; codigo en ASCII.
# Requiere cargar antes scripts\lib\cola-funciones.ps1 y scripts\lib\revision-funciones.ps1.
$script:MaximoDiffPlanificado = 40
$script:DuenosPlan = @('codex', 'claude', 'emilio')
# Las mismas palabras que tarea-codex.ps1 rechaza en una ficha. Si cambian alla, cambian aqui (lo comprueba probar-planificador.ps1).
$script:PalabrasDelicadas = 'pago|cobro|reembols|kushki|\bRLS\b|\bSQL\b|migraci|edge function|supabase|llave|secret|token|contrase|auth|\.env|produccion|producci.n'
$script:RutasCodex = '^artrider-mobile/(src|tests)(/|$)'

# Bloques de PLAN.md. Cada bloque: Id, Nombre, Riesgo, DependeDe, Tareas (lista de hashtables con las claves en minusculas).
function Read-BloquesPlan([string]$Texto) {
    $bloques = @()
    $actual = $null
    $enTareas = $false
    foreach ($linea in ($Texto -split "`r?`n")) {
        if ($linea -match '^##\s+(B\d{2})\s+(.+?)\s*$') {
            $actual = [pscustomobject]@{ Id = $Matches[1]; Nombre = $Matches[2]; Riesgo = ''; DependeDe = ''; Tareas = @() }
            $bloques += $actual
            $enTareas = $false
            continue
        }
        if (-not $actual) { continue }
        if ($linea -match '^##\s') { $actual = $null; $enTareas = $false; continue }
        if ($linea -match '^Riesgo\s*:\s*([^.]+)') { $actual.Riesgo = $Matches[1].Trim().Split(' ')[0].ToLowerInvariant() }
        if ($linea -match 'Depende de\s*:\s*([^.]+)') { $actual.DependeDe = $Matches[1].Trim() }
        if ($linea -match '^Tareas\s*:\s*$') { $enTareas = $true; continue }
        if ($enTareas -and $linea -match '^-\s+id\s*:') {
            $campos = @{}
            foreach ($trozo in ($linea.Substring(1).Trim() -split '\s\|\s')) {
                $i = $trozo.IndexOf(':')
                if ($i -lt 1) { continue }
                $campos[$trozo.Substring(0, $i).Trim().ToLowerInvariant()] = $trozo.Substring($i + 1).Trim()
            }
            $actual.Tareas += , $campos
        }
    }
    return $bloques
}

# Problemas de una tarea del plan. Lista vacia = se puede registrar tal cual.
function Test-TareaPlan($T, [string[]]$Capas) {
    $p = @()
    $id = "$($T.id)"
    # Un salto de linea o un caracter de control en un campo podria alterar otros campos de la ficha.
    foreach ($clave in @($T.Keys)) { if ("$($T[$clave])" -match '[\x00-\x1f\x7f]') { $p += "caracter de control en $clave" } }
    if ($id -cnotmatch '^[a-z0-9][a-z0-9._-]{1,50}$') { $p += 'id invalido' }
    if ($script:DuenosPlan -cnotcontains "$($T.dueno)") { $p += 'dueno desconocido' }
    if (@('si', 'no') -cnotcontains "$($T.delicado)") { $p += 'delicado debe ser si o no' }
    $diff = 0
    if (-not [int]::TryParse("$($T.diff)", [ref]$diff) -or $diff -lt 1 -or $diff -gt $script:MaximoDiffPlanificado) { $p += "diff debe estar entre 1 y $($script:MaximoDiffPlanificado)" }
    if (-not "$($T.objetivo)".Trim()) { $p += 'falta el objetivo' }
    if (-not "$($T.hecho)".Trim()) { $p += 'falta el criterio de hecho' }
    if ("$($T.riesgo)" -and @('bajo', 'medio') -cnotcontains "$($T.riesgo)") { $p += 'riesgo debe ser bajo o medio' }
    $rutas = @("$($T.alcance)" -split ',' | ForEach-Object { ($_.Trim() -replace '\\', '/').TrimEnd('/') } | Where-Object { $_ })
    if (-not $rutas.Count) { $p += 'falta el alcance' }
    foreach ($r in $rutas) {
        if ($r.ToLowerInvariant() -notmatch '^[a-z0-9._@+()\[\]-]+(/[a-z0-9._@+()\[\]-]+)*$' -or $r -match '(^|/)\.\.?(/|$)') { $p += "alcance no admitido: $r" }
    }
    # Lo que el ciclo puede tomar (codex o claude, no delicado) no menciona temas delicados y se queda en la app o en docs.
    $tomable = (@('codex', 'claude') -ccontains "$($T.dueno)" -and "$($T.delicado)" -ceq 'no')
    if ($tomable) {
        $texto = "$($T.objetivo)`n$($T.hecho)"
        if ($texto -match "(?i)$($script:PalabrasDelicadas)") { $p += 'el texto menciona un tema delicado (pagos, SQL, auth, llaves...)' }
        foreach ($r in $rutas) { if ($r.ToLowerInvariant() -notmatch '^(artrider-mobile|docs)/') { $p += "el ciclo solo toma artrider-mobile/ o docs/: $r" } }
    }
    if ("$($T.dueno)" -ceq 'codex') {
        foreach ($r in $rutas) {
            if ($r -notmatch $script:RutasCodex) { $p += "codex solo trabaja en artrider-mobile/src o tests: $r" }
            elseif (Test-RutaDelicada $r $Capas) { $p += "capa delicada para codex: $r" }
            if ($r -match '(^|/)(package\.json|pnpm-lock\.yaml)$') { $p += "codex no toca dependencias: $r" }
        }
        if ("$($T.delicado)" -ceq 'si') { $p += 'una tarea delicada no puede ser de codex' }
    }
    return $p
}

# Si dos tareas nuevas comparten archivos, la segunda espera a la primera (no se ejecutan a la vez).
# $Previas son las filas ya en la cola sin cerrar (Id y Alcance en minusculas): tambien cuentan para el cruce.
function Add-DependenciasPorAlcance($Tareas, $Previas = @()) {
    $vistas = @($Previas)
    foreach ($t in $Tareas) {
        $mio = @("$($t.alcance)" -split ',' | ForEach-Object { ($_.Trim() -replace '\\', '/').ToLowerInvariant().TrimEnd('/') } | Where-Object { $_ })
        $deps = @("$($t.depende)" -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^(-|ninguna?)$' })
        foreach ($v in $vistas) {
            if ($deps -cnotcontains $v.Id -and (Test-AlcancesSeSolapan $mio $v.Alcance)) { $deps += $v.Id }
        }
        $t.depende = if ($deps.Count) { $deps -join ', ' } else { '' }
        $vistas += [pscustomobject]@{ Id = "$($t.id)"; Alcance = $mio }
    }
    return $Tareas
}

# Ficha en el formato de PLANTILLA_TAREA.md mas los campos del ciclo (Bloque, Depende de, Riesgo).
function New-FichaTexto($T, [string]$Bloque) {
    $riesgo = if ("$($T.riesgo)") { "$($T.riesgo)" } else { 'bajo' }
    $depende = if ("$($T.depende)") { "$($T.depende)" } else { 'ninguna' }
    $prohibido = @('pagos', 'RLS', 'SQL', 'Edge Functions', 'llaves', '.env', 'art-rider/', 'supabase/')
    if ("$($T.alcance)" -notmatch '(package\.json|pnpm-lock\.yaml)') { $prohibido += @('package.json', 'pnpm-lock.yaml') }
    $iphone = if ("$($T.iphone)") { "$($T.iphone)" } else { 'no' }
    $lineas = @(
        "# Tarea $($T.id)",
        "Implementador: $($T.dueno)",
        "Bloque: $Bloque",
        "Depende de: $depende",
        "Riesgo: $riesgo",
        "Delicado: $(if ("$($T.delicado)" -ceq 'si') { 'si' } else { 'no' })",
        "Alcance: $($T.alcance)",
        "Objetivo: $($T.objetivo)",
        "Hecho cuando: $($T.hecho)",
        'Sin cambiar: aspecto visual, textos visibles, logica de negocio, dependencias.',
        "Limite de diff: $($T.diff)",
        "Prohibido: $($prohibido -join ', ')",
        "Prueba en iPhone necesaria: $iphone"
    )
    return ($lineas -join "`n") + "`n"
}

# Campo de una ficha (primera coincidencia) o ''.
function Get-CampoFicha([string]$Texto, [string]$Campo) {
    if ($Texto -match "(?m)^\s*$([Regex]::Escape($Campo))\s*:\s*(.*?)\s*$") { return $Matches[1] }
    return ''
}

function Get-RamaTarea($T, [string]$Tipo = 'chore') { return "$Tipo/$($T.id)" }
