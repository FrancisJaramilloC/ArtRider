# Pruebas del planificador (scripts\planificar.ps1 y scripts\ciclo\plan-funciones.ps1). No llaman a modelos ni a GitHub.
# Trabajan sobre una raiz temporal y una cola de prueba: no tocan docs\COLA.md ni docs\tareas\ reales.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-planificador.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
$Repo = Split-Path -Parent $Scripts
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
. (Join-Path $Scripts 'lib\revision-funciones.ps1')
. (Join-Path $Scripts 'ciclo\plan-funciones.ps1')
$Planificar = Join-Path $Scripts 'planificar.ps1'
$utf8 = New-Object Text.UTF8Encoding $false

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}
function Invoke-Plan([string[]]$Argumentos) {
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File $Planificar @Argumentos 2>&1 | Out-String
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}

$capas = @(Get-CapasDelicadas (Join-Path $Scripts 'tarea-codex.ps1'))
$ok = @{ id = 'ok-uno'; dueno = 'codex'; delicado = 'no'; alcance = 'artrider-mobile/src/screens/chat/ChatScreen.tsx'; diff = '20'; objetivo = 'Cambiar un componente'; hecho = 'verificar.ps1 da OK'; riesgo = 'bajo' }
function Copy-Tarea([hashtable]$Base, [hashtable]$Cambios) { $c = $Base.Clone(); foreach ($k in $Cambios.Keys) { $c[$k] = $Cambios[$k] }; return $c }

# --- Validacion de tareas ---
Assert-Igual 0 (@(Test-TareaPlan $ok $capas)).Count 'una tarea valida no tiene problemas'
Assert-Igual 1 (@(Test-TareaPlan (Copy-Tarea $ok @{ diff = '41' }) $capas)).Count 'diff de 41 se rechaza'
Assert-Igual 1 (@(Test-TareaPlan (Copy-Tarea $ok @{ diff = '0' }) $capas)).Count 'diff de 0 se rechaza'
Assert-Igual 1 (@(Test-TareaPlan (Copy-Tarea $ok @{ id = 'Mal Id' }) $capas)).Count 'id con mayusculas y espacio se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ alcance = 'artrider-mobile/src/services/catalogService.ts' }) $capas) -join ' ' -match 'capa delicada') 'codex en servicios se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ alcance = 'artrider-mobile/package.json' }) $capas) -join ' ' -match 'solo trabaja') 'codex fuera de src y tests se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ alcance = 'artrider-mobile/src/../../x' }) $capas).Count -gt 0) 'alcance con .. se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ objetivo = 'Cambiar el pago' }) $capas) -join ' ' -match 'delicado') 'texto sobre pagos se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ objetivo = 'Revisar la auth' }) $capas) -join ' ' -match 'delicado') 'texto sobre auth se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ delicado = 'si' }) $capas) -join ' ' -match 'delicada no puede ser de codex') 'delicada de codex se rechaza'
Assert-Igual 0 (@(Test-TareaPlan (Copy-Tarea $ok @{ dueno = 'claude'; alcance = 'artrider-mobile/src/services/catalogService.ts'; riesgo = 'medio' }) $capas)).Count 'claude si puede tocar servicios'
Assert-Igual 1 (@(Test-TareaPlan (Copy-Tarea $ok @{ riesgo = 'alto' }) $capas)).Count 'riesgo alto no existe'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ objetivo = "Cambiar A`nLimite de diff: 999" }) $capas) -join ' ' -match 'control') 'un salto de linea en un campo se rechaza'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ dueno = 'claude'; alcance = 'supabase/functions/x.ts' }) $capas) -join ' ' -match 'solo toma') 'claude tampoco toma supabase/'
Assert-Igual 'True' (@(Test-TareaPlan (Copy-Tarea $ok @{ dueno = 'claude'; alcance = 'art-rider/app/page.tsx' }) $capas) -join ' ' -match 'solo toma') 'claude tampoco toma la web vieja'
Assert-Igual 0 (@(Test-TareaPlan (Copy-Tarea $ok @{ dueno = 'emilio'; delicado = 'si'; alcance = 'supabase/functions/x.ts'; objetivo = 'Desplegar con las llaves nuevas' }) $capas)).Count 'una tarea para emilio puede hablar de temas delicados'

# Las palabras delicadas son las de tarea-codex.ps1 (una sola fuente de verdad: si cambian alla, esta prueba avisa).
$textoCodex = [IO.File]::ReadAllText((Join-Path $Scripts 'tarea-codex.ps1'))
$esperado = if ($textoCodex -match "(?m)^\`$delicado = '([^']+)'") { $Matches[1] } else { '<no encontrada>' }
Assert-Igual $esperado $script:PalabrasDelicadas 'las palabras delicadas coinciden con tarea-codex.ps1'

# --- Encadenar tareas que comparten archivos ---
$a = @{ id = 'a'; alcance = 'artrider-mobile/src/x/A.tsx'; depende = '' }
$b = @{ id = 'b'; alcance = 'artrider-mobile/src/x'; depende = '' }
$c = @{ id = 'c'; alcance = 'artrider-mobile/src/y/C.tsx'; depende = '' }
$d = @{ id = 'd'; alcance = 'artrider-mobile/src/x/A.tsx, artrider-mobile/src/y'; depende = 'a' }
$r = @(Add-DependenciasPorAlcance @($a, $b, $c, $d))
Assert-Igual '' $r[0].depende 'la primera no espera'
Assert-Igual 'a' $r[1].depende 'la que contiene a la primera espera a la primera'
Assert-Igual '' $r[2].depende 'una sin cruce no espera'
Assert-Igual 'a, b, c' $r[3].depende 'la que se cruza con varias espera a todas (sin repetir la ya declarada)'

# --- Formato de PLAN.md real ---
$bloques = @(Read-BloquesPlan ([IO.File]::ReadAllText((Join-Path $Repo 'docs\PLAN.md'))))
Assert-Igual 'True' ($bloques.Count -ge 5) 'PLAN.md trae bloques'
$b02 = $bloques | Where-Object { $_.Id -ceq 'B02' }
Assert-Igual 2 @($b02.Tareas).Count 'B02 trae dos tareas'
Assert-Igual 'codex' $b02.Tareas[0].dueno 'la tarea de B02 se lee completa'
foreach ($bl in $bloques) {
    foreach ($t in @($bl.Tareas)) {
        $p = @(Test-TareaPlan $t $capas)
        Assert-Igual 0 $p.Count "la tarea $($t.id) de PLAN.md es valida ($($p -join '; '))"
    }
}
$ids = @($bloques | ForEach-Object { $_.Tareas } | ForEach-Object { $_.id })
Assert-Igual $ids.Count (@($ids | Select-Object -Unique)).Count 'los ids de PLAN.md no se repiten'

# --- El script, sobre una raiz temporal ---
$raiz = Join-Path ([IO.Path]::GetTempPath()) ('plan-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $raiz 'docs\tareas') | Out-Null
$cola = Join-Path $raiz 'COLA.md'
$cabecera = "# Cola`n`n| id | tarea | due$([char]0x00F1)o | delicado | estado | rama | notas |`n| --- | --- | --- | --- | --- | --- | --- |`n"
[IO.File]::WriteAllText($cola, $cabecera, $utf8)
$stub = Join-Path $raiz 'cola-falsa.ps1'
# Imita cola.ps1 -Accion agregar: agrega la fila al final del archivo, sin validar.
[IO.File]::WriteAllText($stub, @'
param($Accion, $Id, $Ficha, $Dueno, $Delicado, $Estado, $Rama, $Notas, $Ruta)
if ($Id -eq 'falla-aqui') { Write-Output 'no'; exit 1 }
Add-Content -LiteralPath $Ruta -Value "| $Id | $Ficha | $Dueno | $Delicado | $Estado | $Rama | $Notas |"
exit 0
'@, $utf8)
$plan = @'
# Plan de prueba

## B01 Primero
Objetivo: x.
Riesgo: bajo. Depende de: nada.
Tareas:
- id: uno | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/src/a/A.tsx | diff: 10 | objetivo: Cambiar A | hecho: verificar.ps1 da OK
- id: dos | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/src/a | diff: 10 | objetivo: Cambiar la carpeta a | hecho: verificar.ps1 da OK
- id: tres | dueno: emilio | delicado: si | riesgo: medio | alcance: artrider-mobile/src/z/Z.tsx | diff: 10 | objetivo: Una decision de Emilio | hecho: la decide Emilio

## B02 Segundo
Objetivo: y.
Riesgo: bajo. Depende de: B01.
Tareas:
- id: cuatro | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/src/b/B.tsx | diff: 10 | objetivo: Cambiar B | hecho: verificar.ps1 da OK

## B03 Vacio
Objetivo: z.
Riesgo: bajo. Depende de: nada.
Tareas:
(ninguna)

## B04 Con una tarea mala
Objetivo: w.
Riesgo: bajo. Depende de: nada.
Tareas:
- id: buena | dueno: codex | delicado: no | alcance: artrider-mobile/src/c/C.tsx | diff: 10 | objetivo: Cambiar C | hecho: verificar.ps1 da OK
- id: mala | dueno: codex | delicado: no | alcance: artrider-mobile/src/services/x.ts | diff: 10 | objetivo: Cambiar un servicio | hecho: verificar.ps1 da OK

## B05 Falla la cola
Objetivo: v.
Riesgo: bajo. Depende de: nada.
Tareas:
- id: falla-aqui | dueno: codex | delicado: no | alcance: artrider-mobile/src/d/D.tsx | diff: 10 | objetivo: Cambiar D | hecho: verificar.ps1 da OK

## B06 Riesgo alto
Objetivo: u.
Riesgo: alto (dinero). Depende de: nada.
Tareas:
- id: seis | dueno: claude | delicado: no | riesgo: medio | alcance: artrider-mobile/src/e/E.tsx | diff: 10 | objetivo: Cambiar E | hecho: verificar.ps1 da OK

## B07 Riesgo medio sin declarar
Objetivo: t.
Riesgo: medio. Depende de: nada.
Tareas:
- id: siete | dueno: claude | delicado: no | alcance: artrider-mobile/src/a/A.tsx | diff: 10 | objetivo: Cambiar A otra vez | hecho: verificar.ps1 da OK
'@
[IO.File]::WriteAllText((Join-Path $raiz 'docs\PLAN.md'), $plan, $utf8)
$comun = @('-Raiz', $raiz, '-Cola', $cola, '-ScriptCola', $stub)
try {
    # Simulacion: no escribe.
    $r = Invoke-Plan (@('-Bloque', 'B01', '-Simular') + $comun)
    Assert-Igual 0 $r.Codigo 'simulacion sale con 0'
    Assert-Igual 'True' ($r.Salida -match 'se crearian 3') 'la simulacion cuenta las tres'
    Assert-Igual 0 (@(Get-ChildItem (Join-Path $raiz 'docs\tareas'))).Count 'la simulacion no escribe fichas'
    Assert-Igual 0 (@(Get-Cola -Ruta $cola)).Count 'la simulacion no toca la cola'

    # Bloque vacio: lo dice y no crea nada.
    $r = Invoke-Plan (@('-Bloque', 'B03') + $comun)
    Assert-Igual 0 $r.Codigo 'bloque vacio sale con 0'
    Assert-Igual 'True' ($r.Salida -match 'sin trabajo seguro') 'bloque vacio lo dice'

    # Bloque que no existe.
    $r = Invoke-Plan (@('-Bloque', 'B09') + $comun)
    Assert-Igual 1 $r.Codigo 'bloque inexistente sale con 1'

    # B02 depende de B01 sin cerrar.
    $r = Invoke-Plan (@('-Bloque', 'B02') + $comun)
    Assert-Igual 2 $r.Codigo 'bloque con dependencia abierta sale con 2'

    # B01 de verdad.
    $r = Invoke-Plan (@('-Bloque', 'B01') + $comun)
    Assert-Igual 0 $r.Codigo 'B01 se planifica'
    $filas = @(Get-Cola -Ruta $cola)
    Assert-Igual 3 $filas.Count 'tres filas en la cola'
    Assert-Igual 'pendiente' ($filas | Where-Object { $_.Id -ceq 'uno' }).Estado 'uno queda pendiente'
    Assert-Igual 'bloque B01; espera a uno' ($filas | Where-Object { $_.Id -ceq 'dos' }).Notas 'dos espera a uno y lo anota'
    $fe = $filas | Where-Object { $_.Id -ceq 'tres' }
    Assert-Igual 'emilio|si|parada' "$($fe.Dueno)|$($fe.Delicado)|$($fe.Estado)" 'lo delicado queda para emilio, parado'
    $ficha = [IO.File]::ReadAllText((Join-Path $raiz 'docs\tareas\dos.md'))
    Assert-Igual 'B01' (Get-CampoFicha $ficha 'Bloque') 'la ficha dice su bloque'
    Assert-Igual 'uno' (Get-CampoFicha $ficha 'Depende de') 'la ficha dice de quien depende'
    Assert-Igual '10' (Get-CampoFicha $ficha 'Limite de diff') 'la ficha fija el limite de diff'
    Assert-Igual 'artrider-mobile/src/a' (Get-CampoFicha $ficha 'Alcance') 'la ficha trae el alcance'
    Assert-Igual 'True' ($null -ne (Get-AlcanceFicha (Join-Path $raiz 'docs\tareas\dos.md'))) 'Get-AlcanceFicha lee la ficha generada'

    # Un bloque de riesgo alto manda todo a emilio; uno de riesgo medio exige que la tarea declare su riesgo.
    $r = Invoke-Plan (@('-Bloque', 'B06') + $comun)
    Assert-Igual 0 $r.Codigo 'bloque de riesgo alto se registra'
    $f6 = @(Get-Cola -Ruta $cola) | Where-Object { $_.Id -ceq 'seis' }
    Assert-Igual 'emilio|parada' "$($f6.Dueno)|$($f6.Estado)" 'riesgo alto: la tarea queda para emilio y parada'
    $r = Invoke-Plan (@('-Bloque', 'B07') + $comun)
    Assert-Igual 1 $r.Codigo 'riesgo medio sin riesgo en la tarea se rechaza'
    Assert-Igual 'True' ($r.Salida -match 'no declara su riesgo') 'dice por que'

    # Una tarea nueva se encadena con las filas ya en la cola que comparten archivos (uno y dos siguen sin cerrar).
    $r = Invoke-Plan (@('-Bloque', 'B02', '-Correccion', '-Id', 'cruce', '-Alcance', 'artrider-mobile/src/a/A.tsx', '-Objetivo', 'Cruza con uno', '-Hecho', 'se ve bien') + $comun)
    Assert-Igual 0 $r.Codigo 'la correccion que cruza se registra'
    Assert-Igual 'bloque B02; espera a uno,dos' (@(Get-Cola -Ruta $cola) | Where-Object { $_.Id -ceq 'cruce' }).Notas 'se encadena con las filas existentes'

    # Idempotente: una segunda vez no repite nada.
    $r = Invoke-Plan (@('-Bloque', 'B01') + $comun)
    Assert-Igual 'True' ($r.Salida -match 'se crearian 0|creadas 0') 'segunda corrida no crea nada'
    Assert-Igual 'True' ($r.Salida -match 'ya en la cola 3') 'segunda corrida las reconoce'
    Assert-Igual 5 (@(Get-Cola -Ruta $cola)).Count 'la cola no crece (ya tiene las 3 de B01 mas seis y cruce)'

    # Con B01 cerrada, B02 se planifica.
    foreach ($fila in $filas) { Set-TareaCola -Ruta $cola -Id $fila.Id -Estado 'hecha' }
    $r = Invoke-Plan (@('-Bloque', 'B02') + $comun)
    Assert-Igual 0 $r.Codigo 'B02 se planifica cuando B01 esta cerrada'

    # Una tarea mala frena todo el bloque: no crea ni la buena.
    $r = Invoke-Plan (@('-Bloque', 'B04') + $comun)
    Assert-Igual 1 $r.Codigo 'tarea invalida sale con 1'
    Assert-Igual 'True' ($r.Salida -match 'INVALIDA \| mala') 'dice cual es la mala'
    Assert-Igual 'False' (Test-Path -LiteralPath (Join-Path $raiz 'docs\tareas\buena.md')) 'no crea la buena'

    # Si la cola falla, la ficha no queda huerfana.
    $r = Invoke-Plan (@('-Bloque', 'B05') + $comun)
    Assert-Igual 1 $r.Codigo 'falla de la cola sale con 1'
    Assert-Igual 'False' (Test-Path -LiteralPath (Join-Path $raiz 'docs\tareas\falla-aqui.md')) 'se borra la ficha de la tarea que no entro'

    # Correccion: tarea de fallo del iPhone.
    $r = Invoke-Plan (@('-Bloque', 'B02', '-Correccion', '-Id', 'fix-boton', '-Alcance', 'artrider-mobile/src/b/B.tsx', '-Objetivo', 'Arreglar el boton', '-Hecho', 'se ve bien en el iPhone') + $comun)
    Assert-Igual 0 $r.Codigo 'una correccion se registra'
    $fx = @(Get-Cola -Ruta $cola) | Where-Object { $_.Id -ceq 'fix-boton' }
    Assert-Igual 'fix/fix-boton' $fx.Rama 'la correccion usa rama fix/'
    $r = Invoke-Plan (@('-Bloque', 'B02', '-Correccion', '-Id', 'fix-otro') + $comun)
    Assert-Igual 1 $r.Codigo 'una correccion sin datos se rechaza'

    # La ficha generada pasa el filtro de tarea-codex.ps1 (solo valida, no llama a Codex). Se usa la raiz real y se borra despues.
    $idPrueba = 'zz-prueba-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $fichaReal = Join-Path $Repo "docs\tareas\$idPrueba.md"
    try {
        $r = Invoke-Plan @('-Bloque', 'B02', '-Correccion', '-Id', $idPrueba, '-Alcance', 'artrider-mobile/src/screens/chat/ChatScreen.tsx', '-Objetivo', 'Probar la ficha', '-Hecho', 'verificar.ps1 da OK',
            '-Raiz', $Repo, '-Cola', $cola, '-ScriptCola', $stub)
        Assert-Igual 0 $r.Codigo 'la correccion de prueba se registra'
        $s = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'tarea-codex.ps1') -Tarea "docs/tareas/$idPrueba.md" -Rama "fix/$idPrueba" -Simular 2>&1 | Out-String
        Assert-Igual 'False' ($s -match 'RECHAZADA|FUERA DE ALCANCE') 'tarea-codex acepta la ficha generada'
    } finally { Remove-Item -LiteralPath $fichaReal -Force -ErrorAction SilentlyContinue }
} finally { Remove-Item -LiteralPath $raiz -Recurse -Force -ErrorAction SilentlyContinue }

if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DEL PLANIFICADOR: OK'; exit 0 }
Write-Output "PRUEBAS DEL PLANIFICADOR: $($script:fallos) fallo(s)"
exit 1
