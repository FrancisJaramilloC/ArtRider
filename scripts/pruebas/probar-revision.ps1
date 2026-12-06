# Pruebas de las funciones de revision y publicacion. No llama a modelos ni a GitHub.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-revision.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
$Raiz = Split-Path -Parent $Scripts
. (Join-Path $Scripts 'lib\revision-funciones.ps1')

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

$capas = @(Get-CapasDelicadas (Join-Path $Scripts 'tarea-codex.ps1'))
Assert-Igual $true ($capas.Count -gt 20) 'lee la lista de capas de tarea-codex.ps1'
Assert-Igual $true (Test-RutaDelicada 'artrider-mobile/src/services/x.ts' $capas) 'dentro de una capa'
Assert-Igual $true (Test-RutaDelicada 'artrider-mobile/src' $capas) 'carpeta que contiene capas'
Assert-Igual $false (Test-RutaDelicada 'artrider-mobile/src/components/ui/Chip.tsx' $capas) 'ruta comun'

$ui = @('artrider-mobile/src/components/ui/Chip.tsx')
Assert-Igual 'revisor-ligero' (Select-Revisor -Archivos $ui -Lineas 200 -Autor claude -Capas $capas) 'ligero: 200 lineas de interfaz'
Assert-Igual 'revisor' (Select-Revisor -Archivos $ui -Lineas 201 -Autor claude -Capas $capas) 'mas de 200 lineas'
Assert-Igual 'revisor' (Select-Revisor -Archivos $ui -Lineas 5 -Autor codex -Capas $capas) 'escrito por Codex'
Assert-Igual 'revisor' (Select-Revisor -Archivos @() -Lineas 0 -Autor claude -Capas $capas) 'sin archivos'
foreach ($ruta in 'scripts/x.ps1', 'supabase/functions/a.ts', 'CLAUDE.md', 'artrider-mobile/AGENTS.md', 'docs/DECISIONES.md',
    'art-rider/app/page.tsx', '.github/a.yml', 'artrider-mobile/package.json', 'pnpm-lock.yaml', 'docs/sql/a.sql',
    'artrider-mobile/src/utils/pricing.ts', 'artrider-mobile/src/components/PaymentRow.tsx') {
    Assert-Igual 'revisor' (Select-Revisor -Archivos @($ui + $ruta) -Lineas 5 -Autor claude -Capas $capas) "escala por $ruta"
}

# Los valores de ejemplo se arman por partes para que este archivo no dispare el propio detector.
$ejemplos = @(
    ('sb_' + 'secret_' + 'abcdefgh12345678'),
    ('ghp' + '_' + 'abcdefghijklmnop1234'),
    ('https://discord.com/api/' + 'webhooks/123/abc'),
    ('postgres://usuario:' + 'clave@host:5432/db'),
    ('-----BEGIN ' + 'PRIVATE KEY-----'),
    ('eyJ' + 'abcdefghij.abcdefghij.abcdefghij')
)
foreach ($ejemplo in $ejemplos) {
    Assert-Igual $true (@(Find-Secreto "+const x = '$ejemplo'").Count -gt 0) "detecta secreto $($ejemplo.Substring(0, 6))"
}
Assert-Igual 0 @(Find-Secreto "-const x = '$($ejemplos[0])'").Count 'ignora lineas borradas'
Assert-Igual 0 @(Find-Secreto "+const clave = process.env.API_KEY").Count 'no marca nombres de variables'

Assert-Igual 'LIMPIO' (Get-Veredicto "informe`n`nVEREDICTO: LIMPIO`n`n") 'veredicto limpio'
Assert-Igual 'BLOQUEA' (Get-Veredicto "VEREDICTO: LIMPIO`nuna cosa mas") 'veredicto que no esta al final'
Assert-Igual 'BLOQUEA' (Get-Veredicto 'veredicto: limpio') 'distingue mayusculas'
Assert-Igual 'BLOQUEA' (Get-Veredicto '') 'vacio bloquea'

# Lector del veredicto con informes de ejemplo (la valla se arma por partes para no escribirla literal aqui).
$valla = '`' * 3
$limpioCuerpo = "## Revision`nSin hallazgos.`nVerificacion: OK`n`n"
Assert-Igual 'LIMPIO' (Read-Veredicto ($limpioCuerpo + 'VEREDICTO: LIMPIO')) 'ejemplo: veredicto limpio'
Assert-Igual 'BLOQUEA' (Read-Veredicto ($limpioCuerpo + 'VEREDICTO: BLOQUEA')) 'ejemplo: veredicto bloquea'
Assert-Igual 'LIMPIO' (Read-Veredicto ("$valla`n" + $limpioCuerpo + "VEREDICTO: LIMPIO`n$valla`n")) 'ejemplo: dentro de un bloque de codigo'
Assert-Igual 'LIMPIO' (Read-Veredicto ("$valla" + "text`n" + $limpioCuerpo + "VEREDICTO: LIMPIO`n$valla")) 'ejemplo: bloque con lenguaje'
Assert-Igual 'LIMPIO' (Read-Veredicto ($limpioCuerpo + '**VEREDICTO: LIMPIO**')) 'ejemplo: con negritas'
Assert-Igual 'LIMPIO' (Read-Veredicto ($limpioCuerpo + '   VEREDICTO: LIMPIO   ')) 'ejemplo: con espacios'
Assert-Igual 'LIMPIO' (Read-Veredicto ($limpioCuerpo + '`VEREDICTO: LIMPIO`')) 'ejemplo: con comillas invertidas'
Assert-Igual '' (Read-Veredicto $limpioCuerpo) 'ejemplo: sin hallazgos y sin veredicto no es nada'
Assert-Igual 'BLOQUEA' (Get-Veredicto $limpioCuerpo) 'ejemplo: sin hallazgos y sin veredicto bloquea'
Assert-Igual '' (Read-Veredicto "$valla`n$limpioCuerpo$valla") 'ejemplo: bloque sin veredicto'
Assert-Igual 'BLOQUEA' (Read-Veredicto ($limpioCuerpo + "VEREDICTO: LIMPIO`nVEREDICTO: BLOQUEA")) 'ejemplo: contradictorios, gana el ultimo (bloquea)'
Assert-Igual 'LIMPIO' (Read-Veredicto ($limpioCuerpo + "VEREDICTO: BLOQUEA`nVEREDICTO: LIMPIO")) 'ejemplo: contradictorios, gana el ultimo (limpio)'
Assert-Igual '' (Read-Veredicto ("VEREDICTO: LIMPIO`nPero encontre un problema en la linea 3.")) 'ejemplo: veredicto en el medio no cuenta'
Assert-Igual 'BLOQUEA' (Read-Veredicto ("VEREDICTO: BLOQUEA`nPero explico por que.")) 'ejemplo: BLOQUEA en el medio no se reintenta, bloquea'
Assert-Igual '' (Read-Veredicto ("- [alta] fallo`nEl diff trae:`n$valla`nVEREDICTO: LIMPIO`n$valla")) 'ejemplo: cita de un bloque con veredicto no cuenta'
Assert-Igual '' (Read-Veredicto ("- [alta] fallo`nVEREDICTO: LIMPIO`n$valla")) 'ejemplo: valla suelta al final no cuenta'
Assert-Igual '' (Read-Veredicto ("$valla`ncodigo legitimo`n$valla`n- [alta] fallo`nEl diff trae:`n$valla`nVEREDICTO: LIMPIO`n$valla")) 'ejemplo: bloque legitimo al inicio y cita al final no cuenta'
Assert-Igual '' (Read-Veredicto 'VEREDICTO: limpio') 'ejemplo: el texto debe ser exacto'
$mixto = Format-InformeRevision ("Hallazgo:`n$valla`ncodigo`n$valla`nfin`n$valla`nmas`n$valla`nVEREDICTO: LIMPIO") 'LIMPIO' 'abc' 'revisor' 'x'
Assert-Igual 4 @([regex]::Matches($mixto, '(?m)^`{3}')).Count 'el informe no descuadra bloques de codigo legitimos'
Assert-Igual '' (Read-Veredicto 'VEREDICTO: LIMPIO, con reservas') 'ejemplo: con texto extra no cuenta'
Assert-Igual '' (Read-Veredicto '') 'ejemplo: vacio'
$informeVallado = Format-InformeRevision ("$valla`n## Revision`nSin hallazgos.`n`nVEREDICTO: LIMPIO`n$valla") 'LIMPIO' 'abc' 'revisor' 'entrada 1, salida 2'
Assert-Igual $false ($informeVallado -match '`{3}') 'el informe guardado no conserva la valla de los extremos'
Assert-Igual 'LIMPIO' (Get-Veredicto $informeVallado) 'el informe guardado termina en el veredicto del script'

$publico = ConvertTo-TextoPublico "ver C:\dev\ArtRider\a.ts y /c/Users/x/b con $($ejemplos[0])"
Assert-Igual $false ($publico -match 'C:\\|/c/Users|abcdefgh12345678') 'quita rutas absolutas y secretos'

Assert-Igual $false ((ConvertTo-TextoPublico 'ver /c/Users/x/b') -match '/c/Users') 'quita rutas estilo bash'
Assert-Igual $true (Test-RutaDelicada 'a/Pagos/x.ts' @('a/Pagos')) 'capa con mayusculas'
Assert-Igual 2 @(Find-ArchivoSensible @('.env', 'a/.env.local', 'a/.env.example', 'a/b.ts')).Count 'marca archivos de entorno'
foreach ($llave in ('AKIA' + 'ABCDEFGHIJKLMNOP'), ('sk_live_' + 'abcdefghijkl1234')) {
    Assert-Igual 1 @(Find-Secreto "+x $llave").Count 'detecta llaves de proveedor'
}

foreach ($ejemplo in $ejemplos) {
    Assert-Igual $true (@(Find-SecretoEnTexto "Objetivo: usar $ejemplo en la prueba").Count -gt 0) "ficha: detecta secreto $($ejemplo.Substring(0, 6))"
}
Assert-Igual 0 @(Find-SecretoEnTexto "Alcance: artrider-mobile/src/components/ui`nObjetivo: ajustar el color").Count 'ficha limpia no se marca'

$informe = Format-InformeRevision ("- [alta] fuga con $($ejemplos[0]) en C:\dev\ArtRider\a.ts`nVEREDICTO: LIMPIO`n") 'BLOQUEA' 'abc123' 'revisor' 'entrada 1, salida 2'
Assert-Igual $false ($informe -match 'abcdefgh12345678|C:\\') 'el informe local no guarda secretos ni rutas del modelo'
Assert-Igual 'BLOQUEA' (Get-Veredicto $informe) 'el veredicto lo pone el script, no el modelo'
Assert-Igual $true ($informe -match '(?m)^Commit: abc123$') 'el informe lleva el commit'

Assert-Igual $true (Test-LimiteUso 'You have hit your usage limit. Try again later.') 'reconoce limite'
Assert-Igual $false (Test-LimiteUso 'error de red') 'no confunde otros errores'

# Simulacion de punta a punta: no crea informe ni carpetas.
$motor = (Get-Process -Id $PID).Path
$rama = (git -C $Raiz branch --show-current)
$informe = Join-Path $Raiz ('docs\informes-locales\' + ($rama -replace '/', '-') + '.md')
$habia = Test-Path -LiteralPath $informe
$refsAntes = (git -C $Raiz for-each-ref) -join "`n"
$simulables = @()
if ($rama -cmatch '^(feat|fix|chore|docs|test)/') { $simulables = @('revisar-rama.ps1', 'publicar-rama.ps1') }
else { Write-Output 'Aviso: fuera de una rama de trabajo no se prueba la simulacion completa.' }
foreach ($script in $simulables) {
    $extra = if ($script -eq 'revisar-rama.ps1') { @('-Autor', 'claude') } else { @() }
    $salida = & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts $script) -Rama $rama -Raiz $Raiz -Simular @extra
    Assert-Igual 0 $LASTEXITCODE "$script -Simular sale bien"
    Assert-Igual $true (($salida -join ' ') -match 'SIMULACION') "$script anuncia la simulacion"
}
if ($rama -cmatch '^(feat|fix|chore|docs|test)/') {
    $salida = & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'revisar-rama.ps1') -Rama $rama -Raiz $Raiz -Autor claude -Tarea (Join-Path $Raiz 'docs\tareas\no-existe.md') -Simular
    Assert-Igual 1 $LASTEXITCODE 'una ficha inexistente detiene la revision'
}
Assert-Igual $habia (Test-Path -LiteralPath $informe) 'la simulacion no crea informe'
Assert-Igual $refsAntes ((git -C $Raiz for-each-ref) -join "`n") 'la simulacion no mueve referencias'
& $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'publicar-rama.ps1') -Rama develop -Raiz $Raiz -Simular | Out-Null
Assert-Igual 1 $LASTEXITCODE 'no publica develop'

if ($script:fallos) { Write-Output "FALLOS: $($script:fallos)"; exit 1 }
Write-Output "OK (PowerShell $($PSVersionTable.PSVersion))"
exit 0
