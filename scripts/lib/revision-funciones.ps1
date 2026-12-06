# Funciones comunes para revisar y publicar ramas. Solo definiciones; codigo en ASCII (PowerShell 5.1).
$script:PatronRama = '^(feat|fix|chore|docs|test)/[a-z0-9][a-z0-9._-]*$'

$script:PatronesSecreto = [ordered]@{
    'token JWT'          = 'eyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]{8,}'
    'llave de Supabase'  = '\b(sb_secret|sbp)_[\w-]{12,}'
    'token de GitHub'    = '\b(ghp|gho|ghs|github_pat)_[\w]{16,}'
    'llave de API'       = '\b(sk_live_|sk-ant-|sk-proj-)[\w-]{12,}'
    'llave de AWS'       = '\bAKIA[0-9A-Z]{16}\b'
    'webhook de Discord' = 'discord(app)?\.com/api/webhooks/\d+/[\w-]+'
    'conexion con clave' = 'postgres(ql)?://[^\s:/''"]+:[^\s@''"]+@'
    'llave privada'      = '-----BEGIN [A-Z ]*PRIVATE KEY-----'
}

# La unica lista de capas delicadas vive en tarea-codex.ps1: se lee de su arbol sintactico, sin copiarla.
function Get-CapasDelicadas([Parameter(Mandatory = $true)][string]$RutaTareaCodex) {
    $arbol = [System.Management.Automation.Language.Parser]::ParseFile($RutaTareaCodex, [ref]$null, [ref]$null)
    $asignacion = $arbol.Find({
        param($n)
        $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$CapasDelicadas'
    }, $true)
    if (-not $asignacion) { throw 'No se encontro la lista de capas delicadas en tarea-codex.ps1.' }
    $capas = @($asignacion.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] }, $true) |
        ForEach-Object { $_.Value })
    if ($capas.Count -eq 0) { throw 'La lista de capas delicadas esta vacia.' }
    return $capas
}

function Test-RutaDelicada([string]$Ruta, [string[]]$Capas) {
    $r = ($Ruta -replace '\\', '/').ToLowerInvariant().TrimEnd('/')
    foreach ($capa in $Capas) {
        $c = $capa.ToLowerInvariant()
        if ($r -eq $c -or $r.StartsWith("$c/") -or $c.StartsWith("$r/")) { return $true }
    }
    return $false
}

# Decisiones 17 y 19: el ligero solo ve lo que escribe Claude, chico y fuera de lo delicado.
function Select-Revisor {
    param([string[]]$Archivos, [int]$Lineas, [Parameter(Mandatory = $true)][string]$Autor, [string[]]$Capas)
    if ($Autor -cne 'claude' -or -not $Archivos -or $Lineas -gt 200) { return 'revisor' }
    $escala = '(?i)^(supabase|\.claude|scripts|art-rider|\.codex|\.github|docs/sql|docs/flujo-automatico)/' +
        '|(^|/)(CLAUDE|AGENTS)\.md$|^docs/DECISIONES\.md$|(^|/)(package\.json|pnpm-lock\.yaml)$' +
        '|pago|payment|reembols|refund|kushki|checkout|auth|\brls\b|\.sql$|precio|pricing|earning|llave|secret'
    foreach ($archivo in $Archivos) {
        if ($archivo -match $escala -or (Test-RutaDelicada $archivo $Capas)) { return 'revisor' }
    }
    return 'revisor-ligero'
}

# Devuelve los tipos de secreto presentes en las lineas AGREGADAS de un diff (nunca el valor).
function Find-Secreto([string]$Diff) {
    $agregado = ($Diff.Split("`n") | Where-Object { $_.StartsWith('+') -and -not $_.StartsWith('+++ ') }) -join "`n"
    Find-SecretoEnTexto $agregado
}

# Igual que Find-Secreto, pero sobre un texto completo (una ficha, un plan): no filtra por lineas '+'.
function Find-SecretoEnTexto([string]$Texto) {
    foreach ($nombre in $script:PatronesSecreto.Keys) {
        if ($Texto -cmatch $script:PatronesSecreto[$nombre]) { $nombre }
    }
}

# Texto del informe local: la respuesta del modelo pasa por ConvertTo-TextoPublico antes de guardarse
# y el veredicto final lo pone el script, nunca el modelo.
function Format-InformeRevision([string]$Cuerpo, [string]$Veredicto, [string]$Sha, [string]$Revisor, [string]$Tokens) {
    $sinLinea = $Cuerpo -replace '(?m)^[ \t*_`]*VEREDICTO:.*$', ''
    # Si el modelo envolvio la respuesta entera en un bloque de codigo, se quitan las vallas de los extremos.
    # Solo cuando hay exactamente dos vallas y son la primera y la ultima linea; si no, el markdown queda como vino.
    $filas = @($sinLinea.Trim() -split "`r?`n")
    $vallas = @($filas | Where-Object { $_ -match '^\s*`{3,}' }).Count
    if ($filas.Count -ge 2 -and $vallas -eq 2 -and $filas[0] -match '^\s*`{3,}[\w-]*\s*$' -and $filas[-1] -match '^\s*`{3,}\s*$') {
        $sinLinea = ($filas | Select-Object -Skip 1 | Select-Object -First ($filas.Count - 2)) -join "`n"
    }
    $limpio = (ConvertTo-TextoPublico $sinLinea).Trim()
    return (@($limpio, '', "Commit: $Sha", "Revisor: $Revisor", "Tokens: $Tokens", '', "VEREDICTO: $Veredicto") -join "`n") + "`n"
}

# Archivos de entorno o de llaves: no se publican ni se mandan a un modelo.
function Find-ArchivoSensible([string[]]$Archivos) {
    $Archivos | Where-Object { $_ -match '(?i)(^|/)\.env(?!\.(example|template)$)(\.[\w.-]+)?$|\.(pem|p8|p12|pfx|jks|keystore)$' }
}

# Lo que sale a GitHub o a Discord: sin secretos ni rutas del equipo.
function ConvertTo-TextoPublico([string]$Texto) {
    foreach ($patron in $script:PatronesSecreto.Values) { $Texto = $Texto -replace $patron, '[oculto]' }
    $Texto = $Texto -replace '(?i)(?<![A-Za-z])[A-Z]:[\\/][^\s''"`)\]]+', '[ruta]'
    $Texto = $Texto -replace '(?i)/[a-z]/Users/[^\s''"`)\]]+', '[ruta]'
    return $Texto
}

# Lee el veredicto de la respuesta cruda del revisor. Devuelve 'LIMPIO', 'BLOQUEA' o '' (no hay veredicto).
# Solo cuenta la ULTIMA linea con contenido, despues de quitar las lineas que son solo una valla de codigo.
# Tolera espacios, negritas, cursivas y comillas invertidas alrededor de la linea, pero el texto debe ser exacto
# (mayusculas incluidas). Un veredicto en medio del texto no cuenta; si hay dos al final, gana el ultimo.
function Read-Veredicto([string]$Texto) {
    $lineas = @("$Texto".Split("`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    # Las vallas solo se quitan si envuelven la respuesta entera (primera y ultima linea): una valla suelta
    # al final, o una cita del diff con un VEREDICTO dentro, no puede dar LIMPIO.
    $vallas = @($lineas | Where-Object { $_ -match '^`{3,}' }).Count
    if ($lineas.Count -ge 2 -and $vallas -eq 2 -and $lineas[0] -match '^`{3,}[\w-]*$' -and $lineas[-1] -match '^`{3,}$') {
        $lineas = @($lineas | Select-Object -Skip 1 | Select-Object -First ($lineas.Count - 2))
    }
    if (-not $lineas.Count) { return '' }
    $normales = @($lineas | ForEach-Object { $_.Trim('*', '_', '`', ' ', "`t", "`r") })
    if ($normales[-1] -cmatch '^VEREDICTO: (LIMPIO|BLOQUEA)$') { return $Matches[1] }
    # Un BLOQUEA suelto en medio del texto no es un veredicto valido, pero tampoco se puede reintentar hasta
    # conseguir un LIMPIO: se queda en BLOQUEA.
    if (@($normales | Where-Object { $_ -match '(?i)^VEREDICTO:\s*BLOQUEA' }).Count) { return 'BLOQUEA' }
    return ''
}

# Sin una linea explicita VEREDICTO: LIMPIO el resultado es BLOQUEA; "sin hallazgos" nunca cuenta como LIMPIO.
function Get-Veredicto([string]$Texto) {
    if ((Read-Veredicto $Texto) -ceq 'LIMPIO') { return 'LIMPIO' }
    return 'BLOQUEA'
}

# Solo se aplica a salidas de error. El texto real de un limite no se ha podido comprobar todavia.
function Test-LimiteUso([string]$Texto) {
    return $Texto -match '(?i)usage limit|rate[ _-]?limit|limit (has been )?reached|hit your .{0,30}limit|quota (exceeded|reached)|too many requests|\b429\b'
}

function Get-RutaInforme([string]$RaizRepo, [string]$Rama) {
    return Join-Path $RaizRepo ('docs\informes-locales\' + ($Rama -replace '/', '-') + '.md')
}

# Comprueba que $Raiz esta en la rama pedida y sin cambios pendientes. Devuelve el SHA o lanza.
function Get-ShaRama([string]$Raiz, [string]$Rama, [switch]$PermitirCambios) {
    if ($Rama -cnotmatch $script:PatronRama) { throw 'Rama no permitida: usa feat|fix|chore|docs|test/nombre.' }
    $actual = git -C $Raiz branch --show-current
    if ($LASTEXITCODE -ne 0 -or "$actual" -cne $Rama) { throw "La carpeta indicada no esta en la rama $Rama." }
    $cambios = @(git -C $Raiz status --porcelain --untracked-files=no)
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar git status.' }
    # Un archivo sin versionar en el codigo haria pasar la verificacion de algo que no esta en el commit.
    $sueltos = @(git -C $Raiz status --porcelain --untracked-files=all -- art-rider artrider-mobile supabase scripts)
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar git status.' }
    if (($cambios.Count -or $sueltos.Count) -and -not $PermitirCambios) { throw 'Hay cambios sin commitear.' }
    $sha = git -C $Raiz rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer el HEAD.' }
    return "$sha"
}

# Git escribe el diff directo a un archivo: asi PowerShell 5.1 no cambia la codificacion.
function Get-DiffRama([string]$Raiz) {
    $archivo = [IO.Path]::GetTempFileName()
    try {
        git -C $Raiz diff --no-color --no-ext-diff -U40 "--output=$archivo" origin/develop...HEAD -- . ':(exclude)pnpm-lock.yaml' ':(exclude)artrider-mobile/eslint-suppressions.json'
        if ($LASTEXITCODE -ne 0) { throw 'No se pudo generar el diff contra origin/develop.' }
        return [IO.File]::ReadAllText($archivo)
    } finally { [IO.File]::Delete($archivo) }
}
