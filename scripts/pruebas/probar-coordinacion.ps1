# Pruebas de la coordinacion entre bucles: alcance compartido, misma rama y toma atomica.
# Todo ocurre en carpetas temporales; no lanza modelos ni toca la cola real.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-coordinacion.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
$motor = (Get-Process -Id $PID).Path

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ('coordinacion-' + [Guid]::NewGuid().ToString('N'))
$tareas = Join-Path $temporal 'docs\tareas'
[IO.Directory]::CreateDirectory($tareas) | Out-Null
$utf8 = New-Object Text.UTF8Encoding $false
$encabezado = "| id | tarea | dueno | delicado | estado | rama | notas |`n| --- | --- | --- | --- | --- | --- | --- |`n"
$listaRevision = $script:EstadosCola[2]

function New-Ficha([string]$Id, [string]$Alcance, [string]$Nuevos = '') {
    $texto = "# Tarea $Id`nImplementador: codex`nAlcance: $Alcance`n"
    if ($Nuevos) { $texto += "Archivos nuevos permitidos: $Nuevos`n" }
    [IO.File]::WriteAllText((Join-Path $tareas "$Id.md"), $texto + "Objetivo: algo`n", $utf8)
}
function New-Cola([string[]]$Filas) {
    $ruta = Join-Path $temporal ([Guid]::NewGuid().ToString('N') + '.md')
    [IO.File]::WriteAllText($ruta, $encabezado + ($Filas -join "`n") + "`n", $utf8)
    return $ruta
}
function Get-Fila([string]$Id, [string]$Dueno, [string]$Estado = 'pendiente', [string]$Rama = '') {
    if (-not $Rama) { $Rama = "fix/$Id" }
    "| $Id | docs/tareas/$Id.md | $Dueno | no | $Estado | $Rama | |"
}
function Get-EstadoDe([string]$Ruta, [string]$Id) { (@(Get-Cola -Ruta $Ruta) | Where-Object { $_.Id -ceq $Id }).Estado }
$parar = Join-Path $temporal 'PARAR'

try {
    # --- Alcance de una ficha
    New-Ficha 'f1' 'artrider-mobile/src/components/ui, ArtRider-Mobile/src/screens/X.tsx' 'artrider-mobile/tests/nuevo.test.ts'
    Assert-Igual 'artrider-mobile/src/components/ui,artrider-mobile/src/screens/x.tsx,artrider-mobile/tests/nuevo.test.ts' ((Get-AlcanceFicha (Join-Path $tareas 'f1.md')) -join ',') 'alcance normalizado, con archivos nuevos'
    New-Ficha 'f2' 'artrider-mobile\src\components\ui\' 'ninguno'
    Assert-Igual 'artrider-mobile/src/components/ui' ((Get-AlcanceFicha (Join-Path $tareas 'f2.md')) -join ',') 'barras invertidas y "ninguno"'
    Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'no-existe.md')) 'ficha inexistente'
    [IO.File]::WriteAllText((Join-Path $tareas 'f3.md'), "Objetivo: x`n", $utf8)
    Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'f3.md')) 'ficha sin Alcance'
    New-Ficha 'f4' '<carpetas o archivos permitidos>'
    Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'f4.md')) 'plantilla sin rellenar'
    New-Ficha 'f5' 'artrider-mobile/src/../../supabase'
    Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'f5.md')) 'alcance con ..'
    [IO.File]::WriteAllText((Join-Path $tareas 'f6.md'), "Alcance: `n", $utf8)
    Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'f6.md')) 'Alcance vacio'

    # Fichas de otros duenos pueden traer cualquier cosa: lo que no sea una ruta relativa simple no se compara
    foreach ($raro in 'artrider-mobile/src/*.tsx', '`artrider-mobile/src`', 'c:/dev/ArtRider/x', 'a/b; c/d', '"a/b"', '/etc/x', 'a b/c') {
        New-Ficha 'raro' $raro
        Assert-Igual $null (Get-AlcanceFicha (Join-Path $tareas 'raro.md')) "ruta no simple: $raro"
    }
    New-Ficha 'expo' 'artrider-mobile/src/app/(tabs)/[id].tsx, artrider-mobile/src/app/_layout.tsx'
    Assert-Igual 2 @(Get-AlcanceFicha (Join-Path $tareas 'expo.md')).Count 'rutas de Expo Router con () y []'
    [IO.File]::WriteAllText((Join-Path $tareas 'minus.md'), "alcance: a/b`n", $utf8)
    Assert-Igual 'a/b' ((Get-AlcanceFicha (Join-Path $tareas 'minus.md')) -join ',') 'Alcance en minusculas tambien vale'

    # --- Solapes
    Assert-Igual $true (Test-AlcancesSeSolapan @('a/b') @('a/b')) 'iguales'
    Assert-Igual $true (Test-AlcancesSeSolapan @('a') @('a/b/c.ts')) 'una contiene a la otra'
    Assert-Igual $true (Test-AlcancesSeSolapan @('a/b/c.ts') @('x', 'a')) 'contenida'
    Assert-Igual $false (Test-AlcancesSeSolapan @('a/b') @('a/bc')) 'prefijo de texto no es solape'
    Assert-Igual $false (Test-AlcancesSeSolapan @('a/b') @('a/c', 'z')) 'disjuntas'

    # --- Toma con comprobacion: una tarea de claude no toma lo que choca con una de codex en curso
    New-Ficha 'x1' 'artrider-mobile/src/components/ui'
    New-Ficha 'x2' 'artrider-mobile/src/components/ui/Chip.tsx'
    New-Ficha 'x3' 'artrider-mobile/src/screens/provider'
    $cola = New-Cola @((Get-Fila 'x1' 'codex' 'en curso'), (Get-Fila 'x2' 'claude'), (Get-Fila 'x3' 'claude'))
    $t = Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal
    Assert-Igual 'x3' $t.Id 'salta la que choca y toma la siguiente'
    Assert-Igual 'pendiente' (Get-EstadoDe $cola 'x2') 'la que choca sigue pendiente'
    Assert-Igual 'en curso' (Get-EstadoDe $cola 'x3') 'la tomada queda en curso'
    $t = Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal
    Assert-Igual $null $t 'no queda nada tomable'

    # --- Un solape que viene solo de "Archivos nuevos permitidos"
    New-Ficha 'n1' 'artrider-mobile/src/screens/provider' 'artrider-mobile/src/components/ui/Nuevo.tsx'
    New-Ficha 'n2' 'artrider-mobile/src/components/ui'
    $cola = New-Cola @((Get-Fila 'n1' 'codex' 'en curso'), (Get-Fila 'n2' 'claude'))
    Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal) 'choca solo por archivos nuevos permitidos'

    # --- La simulacion anuncia lo mismo que la toma real
    $cola = New-Cola @((Get-Fila 'x1' 'codex' 'en curso'), (Get-Fila 'x2' 'claude'), (Get-Fila 'x3' 'claude'))
    $salida = & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'cola.ps1') -Accion tomar -Dueno claude -Ruta $cola -RaizFichas $temporal -Simular
    Assert-Igual $true (($salida -join ' ') -match '\| x3 \|') 'la simulacion salta la que choca'
    Assert-Igual 'pendiente' (Get-EstadoDe $cola 'x3') 'la simulacion no escribe'

    # --- Sin RaizFichas el comportamiento anterior no cambia
    $cola = New-Cola @((Get-Fila 'x1' 'codex' 'en curso'), (Get-Fila 'x2' 'claude'))
    $t = Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar
    Assert-Igual 'x2' $t.Id 'sin comprobacion se toma igual'

    # --- Cualquier estado activo bloquea; hecha, parada y pendiente no
    foreach ($estado in 'en curso', $listaRevision, 'en PR') {
        $cola = New-Cola @((Get-Fila 'x1' 'emilio' $estado), (Get-Fila 'x2' 'codex'))
        Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar -RaizFichas $temporal) "bloquea el estado '$estado'"
    }
    foreach ($estado in 'hecha', 'parada', 'pendiente') {
        $cola = New-Cola @((Get-Fila 'x1' 'codex' $estado), (Get-Fila 'x2' 'claude'))
        Assert-Igual 'x2' (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal).Id "no bloquea el estado '$estado'"
    }

    # --- Misma rama, ficha ilegible o sin alcance: conflicto
    $cola = New-Cola @((Get-Fila 'x1' 'codex' 'en curso' 'fix/compartida'), (Get-Fila 'x3' 'claude' 'pendiente' 'fix/compartida'))
    Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal) 'misma rama es conflicto'
    $cola = New-Cola @((Get-Fila 'f3' 'codex' 'en curso'), (Get-Fila 'x3' 'claude'))
    Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal) 'ficha activa sin alcance es conflicto'
    $cola = New-Cola @((Get-Fila 'zz' 'claude'))
    Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal) 'ficha candidata inexistente es conflicto'
    $cola = New-Cola @((Get-Fila 'x3' 'claude'))
    Assert-Igual 'x3' (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal).Id 'sin otras activas se toma'

    # --- PARAR sigue mandando
    [IO.File]::WriteAllText($parar, '', $utf8)
    $cola = New-Cola @((Get-Fila 'x3' 'claude'))
    Assert-Igual $null (Invoke-TomarTarea -Ruta $cola -Dueno claude -RutaParar $parar -RaizFichas $temporal) 'PARAR no toma nada'
    Remove-Item -LiteralPath $parar

    # --- Carrera: dos procesos toman a la vez tareas de duenos distintos con el mismo alcance; solo uno gana
    New-Ficha 'r1' 'artrider-mobile/src/components/ui'
    New-Ficha 'r2' 'artrider-mobile/src/components/ui/Chip.tsx'
    foreach ($ronda in 1..4) {
        $cola = New-Cola @((Get-Fila 'r1' 'codex'), (Get-Fila 'r2' 'claude'))
        $procesos = foreach ($dueno in 'codex', 'claude') {
            $salida = Join-Path $temporal "carrera-$ronda-$dueno.txt"
            $argumentos = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Scripts 'cola.ps1'), '-Accion', 'tomar',
                '-Dueno', $dueno, '-Ruta', $cola, '-RaizFichas', $temporal)
            Start-Process -FilePath $motor -ArgumentList $argumentos -PassThru -WindowStyle Hidden -RedirectStandardOutput $salida
        }
        foreach ($p in $procesos) { $null = $p.Handle; $p.WaitForExit(60000) | Out-Null }
        $enCurso = @(Get-Cola -Ruta $cola | Where-Object { $_.Estado -ceq 'en curso' })
        Assert-Igual 1 $enCurso.Count "carrera $ronda`: solo una tarea queda en curso"
    }
} finally {
    Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:fallos) { Write-Output "FALLOS: $($script:fallos)"; exit 1 }
Write-Output "OK (PowerShell $($PSVersionTable.PSVersion))"
exit 0
