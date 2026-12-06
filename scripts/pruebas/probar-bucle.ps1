# Pruebas del motor del bucle y de sus funciones. No lanza Codex, ni Claude, ni GitHub, ni Discord:
# los pasos son bloques falsos y la cola es un archivo temporal.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-bucle.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
$Raiz = Split-Path -Parent $Scripts
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
. (Join-Path $Scripts 'lib\revision-funciones.ps1')
. (Join-Path $Scripts 'lib\bucle-funciones.ps1')
$motor = (Get-Process -Id $PID).Path

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ('prueba-bucle-' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($temporal) | Out-Null
$utf8 = New-Object Text.UTF8Encoding $false
$encabezado = "| id | tarea | dueno | delicado | estado | rama | notas |`n| --- | --- | --- | --- | --- | --- | --- |`n"

function New-ColaPrueba([string[]]$Filas) {
    $ruta = Join-Path $temporal ([Guid]::NewGuid().ToString('N') + '.md')
    [IO.File]::WriteAllText($ruta, $encabezado + (($Filas | ForEach-Object { $_ }) -join "`n") + "`n", $utf8)
    return $ruta
}
function Get-EstadoDe([string]$Ruta, [string]$Id) { (@(Get-Cola -Ruta $Ruta) | Where-Object { $_.Id -ceq $Id }).Estado }
$listaRevision = $script:EstadosCola[2]

# Pasos falsos: guardan lo que pasa en $bitacora. El comportamiento se cambia con $config.
$global:bitacora = @()
$global:avisos = @()
function New-PasosFalsos([string]$Ruta, $config) {
    $pasos = New-PasosCola $Ruta (Join-Path $temporal 'PARAR') 'codex'
    if ($config.Parar) { $pasos.Parar = { $true } }
    $pasos.Ficha = { param($t) if ($config.Secreto -contains $t.Id) { 'token JWT' } }.GetNewClosure()
    $pasos.Ejecutar = {
        param($t, $min)
        $global:bitacora += "ejecutar:$($t.Id):$min"
        $r = if ($config.Ejecutar) { $config.Ejecutar[$t.Id] }
        if ($r -is [scriptblock]) { & $r } elseif ($r) { $r } else { @{ Codigo = 0; Salida = 'TAREA x: LISTA PARA REVISION'; Registro = '' } }
    }.GetNewClosure()
    $pasos.Confirmar = {
        param($t)
        $global:bitacora += "confirmar:$($t.Id)"
        if ($config.FalloCommit -contains $t.Id) { throw 'git fallo' }
        'abc123'
    }.GetNewClosure()
    $pasos.Revisar = {
        param($t)
        $global:bitacora += "revisar:$($t.Id)"
        $c = if ($config.Revision) { $config.Revision[$t.Id] }
        @{ Codigo = $(if ($null -ne $c) { $c } else { 0 }); Salida = [string]$config.SalidaRevision }
    }.GetNewClosure()
    $pasos.Publicar = {
        param($t)
        $global:bitacora += "publicar:$($t.Id)"
        if ($config.FalloPublicar -contains $t.Id) { @{ Codigo = 1; Salida = 'fallo' } } else { @{ Codigo = 0; Salida = "PR: 4$($t.Id.Length)`nPUBLICADA" } }
    }.GetNewClosure()
    $pasos.Avisar = { param($m, $n) $global:avisos += "$n|$m" }
    if ($config.Ahora) { $pasos.Ahora = $config.Ahora }
    return $pasos
}
function Start-Escenario([string[]]$Filas, $config, [int]$Max = 3, [int]$Minutos = 120) {
    $global:bitacora = @(); $global:avisos = @()
    $ruta = New-ColaPrueba $Filas
    $fin = Invoke-BucleTareas -Dueno codex -MaxTareas $Max -MaxMinutos $Minutos -Pasos (New-PasosFalsos $ruta $config)
    return @{ Ruta = $ruta; Fin = $fin }
}
function Get-Fila([string]$Id, [string]$Dueno = 'codex', [string]$Delicado = 'no', [string]$Estado = 'pendiente') {
    "| $Id | docs/tareas/$Id.md | $Dueno | $Delicado | $Estado | fix/$Id | |"
}

try {
    # --- Funciones puras
    Assert-Igual 'lista' (Resolve-ResultadoTarea 0 'TAREA x: LISTA PARA REVISION') 'codigo 0 es lista'
    Assert-Igual 'limite' (Resolve-ResultadoTarea 1 "TAREA: FALLO`nYou have hit your usage limit") 'limite en la salida de Codex'
    Assert-Igual 'limite' (Resolve-ResultadoTarea 1 'TAREA: FALLO' 'rate limit reached') 'limite en el registro de Codex'
    Assert-Igual 'fallo' (Resolve-ResultadoTarea 1 "TAREA x: CON FALLO DE VERIFICACION | lineas 429`nFALLO: lint src/a.ts:429") 'un 429 de la verificacion no es limite'
    Assert-Igual 'rechazada' (Resolve-ResultadoTarea 1 'TAREA: RECHAZADA') 'rechazada'
    Assert-Igual 'rechazada' (Resolve-ResultadoTarea 1 'TAREA: FUERA DE ALCANCE') 'fuera de alcance'
    Assert-Igual 'fallo' (Resolve-ResultadoTarea 1 'TAREA: FALLO') 'fallo sin limite'
    Assert-Igual 'limpio' (Resolve-ResultadoRevision 0) 'revision limpia'
    Assert-Igual 'bloquea' (Resolve-ResultadoRevision 2) 'revision bloquea'
    Assert-Igual 'limite' (Resolve-ResultadoRevision 3) 'revision limite'
    Assert-Igual 'fallo' (Resolve-ResultadoRevision 1) 'revision fallo'
    Assert-Igual '12' (Get-NumeroPr "algo`nPR: 12`nPUBLICADA x en el PR #12") 'numero de PR'
    Assert-Igual '' (Get-NumeroPr 'PUBLICADA x en el PR #12') 'sin linea PR no hay numero'
    $inicio = [datetime]'2026-12-06T02:00:00'
    Assert-Igual 30 (Get-MinutosRestantes $inicio 120 ([datetime]'2026-12-06T03:30:00')) 'minutos restantes'
    Assert-Igual 30 (Get-MinutosDeTarea 100) 'tope por tarea'
    Assert-Igual 7 (Get-MinutosDeTarea 7) 'tiempo restante menor al tope'
    Assert-Igual 'fix: ajustar el color' (Get-TituloCommit 'fix/x' "Objetivo: ajustar el color`nOtra" 'x') 'titulo desde el objetivo'
    Assert-Igual 'feat: tarea t1' (Get-TituloCommit 'feat/t1' 'Objetivo: <una frase concreta>' 't1') 'titulo de plantilla sin rellenar'
    Assert-Igual $false ((Get-TituloCommit 'fix/x' ('Objetivo: ver C:\dev\a y ' + ('sb_' + 'secret_' + 'abcdefgh12345678')) 'x') -match 'C:\\|abcdefgh12345678') 'titulo sin rutas ni secretos'

    $comillas = Get-TituloCommit 'fix/x' ('Objetivo: arreglar "esto" y $(whoami) `a` ' + "'b' ; & | > x") 'x'
    Assert-Igual $false ($comillas -match '["$`''&|;>()]' -and $comillas -match '["`$''&|;>]') 'el titulo no lleva comillas ni simbolos de shell'
    Assert-Igual 'fix: arreglar esto y (whoami) a b x' $comillas 'el titulo queda solo con caracteres seguros'
    Assert-Igual 'fix: tarea x' (Get-TituloCommit 'fix/x' 'Objetivo: "$|' 'x') 'un objetivo sin caracteres seguros usa el id'

    # --- Commit por rutas en un repositorio temporal
    $repo = Join-Path $temporal 'repo'
    [IO.Directory]::CreateDirectory($repo) | Out-Null
    git -C $repo init -q
    git -C $repo config user.email 'prueba@example.invalid'; git -C $repo config user.name 'Prueba'
    git -C $repo config commit.gpgsign false
    [IO.File]::WriteAllText((Join-Path $repo 'a.txt'), "uno`n", $utf8)
    git -C $repo add a.txt; git -C $repo commit -q -m base
    Assert-Igual 0 @(Get-RutasCambiadas $repo).Count 'sin cambios no hay rutas'
    $fallo = $false; try { Invoke-CommitTarea $repo 'x' | Out-Null } catch { $fallo = $true }
    Assert-Igual $true $fallo 'sin cambios no hay commit'
    [IO.File]::WriteAllText((Join-Path $repo 'a.txt'), "dos`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $repo 'nuevo.txt'), "n`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $repo 'resumen.md'), "ignorado`n", $utf8)
    [IO.File]::WriteAllText((Join-Path $repo '.gitignore'), "resumen.md`n", $utf8)
    $rutas = @(Get-RutasCambiadas $repo)
    Assert-Igual '.gitignore,a.txt,nuevo.txt' ($rutas -join ',') 'rutas cambiadas, sin las ignoradas'
    $sha = Invoke-CommitTarea $repo 'fix: prueba'
    Assert-Igual (git -C $repo rev-parse HEAD) $sha 'devuelve el SHA'
    Assert-Igual 'fix: prueba' (git -C $repo log -1 --format=%s) 'mensaje del commit'
    [IO.File]::WriteAllText((Join-Path $repo 'a.txt'), "tres`n", $utf8)
    Invoke-CommitTarea $repo 'fix: dice "hola" y ''chau'' -x --amend' | Out-Null
    Assert-Igual 'fix: dice "hola" y ''chau'' -x --amend' (git -C $repo log -1 --format=%s) 'el mensaje con comillas llega entero (git commit -F)'
    Assert-Igual 3 ([int](git -C $repo rev-list --count HEAD)) 'el mensaje raro no cambio el numero de commits'
    Assert-Igual 0 @(git -C $repo status --porcelain).Count 'todo quedo commiteado'
    [IO.File]::WriteAllText((Join-Path $repo '.env'), "X=1`n", $utf8)
    $fallo = $false; try { Invoke-CommitTarea $repo 'x' | Out-Null } catch { $fallo = $true }
    Assert-Igual $true $fallo 'no commitea archivos de entorno'
    Assert-Igual 3 ([int](git -C $repo rev-list --count HEAD)) 'el commit rechazado no avanzo'

    # --- Motor: camino feliz
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b'), (Get-Fila 'c'), (Get-Fila 'd')) @{} 3
    Assert-Igual 0 $e.Fin.Codigo 'feliz: codigo 0'
    Assert-Igual 3 $e.Fin.Resultados.Count 'feliz: respeta el maximo de 3 tareas'
    Assert-Igual 'en PR' (Get-EstadoDe $e.Ruta 'a') 'feliz: a en PR'
    Assert-Igual 'en PR' (Get-EstadoDe $e.Ruta 'c') 'feliz: c en PR'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'd') 'feliz: d sigue pendiente'
    Assert-Igual 'ejecutar:a:30,confirmar:a,revisar:a,publicar:a' (($global:bitacora | Select-Object -First 4) -join ',') 'feliz: orden de los pasos'
    Assert-Igual 4 @($global:avisos | Where-Object { $_ -like 'info|*' }).Count 'feliz: un aviso por tarea y el resumen'
    $resumen = $global:avisos[-1]
    Assert-Igual $true (@($resumen -split "`n").Count -le 15) 'el resumen no pasa de 15 lineas'
    Assert-Igual $true ($resumen -match '3 tarea\(s\), 3 en PR') 'el resumen cuenta los PR'

    # --- Solo toma las del dueno, no delicadas y pendientes
    $e = Start-Escenario @((Get-Fila 'a' 'claude'), (Get-Fila 'b' 'codex' 'si'), (Get-Fila 'c' 'codex' 'no' 'hecha'), (Get-Fila 'd')) @{}
    Assert-Igual 1 $e.Fin.Resultados.Count 'filtro: solo una tarea tomable'
    Assert-Igual 'd' $e.Fin.Resultados[0].Id 'filtro: la tomable es d'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'a') 'filtro: la de claude no se toca'

    # --- Limite de uso: para limpio, sin tomar mas
    $cfg = @{ Ejecutar = @{ a = @{ Codigo = 1; Salida = "TAREA: FALLO`nusage limit reached"; Registro = '' } } }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) $cfg
    Assert-Igual 3 $e.Fin.Codigo 'limite: codigo 3'
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'limite: la tarea queda parada'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') 'limite: no toma la siguiente'
    Assert-Igual $true (@($global:avisos | Where-Object { $_ -like 'parada|*' }).Count -ge 1) 'limite: avisa con nivel parada'

    # --- Dos fallos seguidos paran el bucle
    $cfg = @{ Ejecutar = @{ a = @{ Codigo = 1; Salida = 'TAREA: FALLO'; Registro = '' }; b = @{ Codigo = 1; Salida = 'TAREA x: CON FALLO DE VERIFICACION'; Registro = '' } } }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b'), (Get-Fila 'c')) $cfg
    Assert-Igual 2 $e.Fin.Codigo 'fallos: codigo 2'
    Assert-Igual 2 $e.Fin.Resultados.Count 'fallos: se detiene tras 2'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'c') 'fallos: la tercera queda pendiente'

    # --- Paradas de seguridad: se detienen a la primera, sin tomar la siguiente
    foreach ($salida in 'TAREA: FUERA DE ALCANCE', 'TAREA: RECHAZADA', 'TAREA: DIFF EXCEDIDO') {
        $cfg = @{ Ejecutar = @{ a = @{ Codigo = 1; Salida = $salida; Registro = '' } } }
        $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) $cfg
        Assert-Igual 2 $e.Fin.Codigo "$salida : codigo 2"
        Assert-Igual 1 $e.Fin.Resultados.Count "$salida : no toma otra"
        Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') "$salida : la tarea queda parada"
        Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') "$salida : la segunda no arranca"
        Assert-Igual $false (@($global:bitacora | Where-Object { $_ -like 'ejecutar:b:*' }).Count -gt 0) "$salida : la segunda no se ejecuta"
        Assert-Igual $true (@($global:avisos | Where-Object { $_ -like 'parada|*' }).Count -ge 2) "$salida : avisa con nivel parada"
        Assert-Igual $true ($global:avisos[-1] -like 'parada|Bucle codex*') "$salida : el resumen sale con nivel parada"
    }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) @{ Secreto = @('a') }
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') 'secreto en la ficha: no toma la siguiente'
    Assert-Igual 2 $e.Fin.Codigo 'secreto en la ficha: codigo 2'
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'secreto en la ficha: queda parada'
    Assert-Igual 1 $e.Fin.Resultados.Count 'secreto en la ficha: un solo resultado'
    $cfg = @{ Revision = @{ a = 2 }; SalidaRevision = 'REVISION: SECRETO en el diff.' }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) $cfg
    Assert-Igual 2 $e.Fin.Codigo 'secreto en el diff: codigo 2'
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'secreto en el diff: parada'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') 'secreto en el diff: no toma la siguiente'
    Assert-Igual $false ($global:bitacora -contains 'publicar:a') 'secreto en el diff: no se publica'
    Assert-Igual 'secreto' (Resolve-ResultadoRevision 2 "REVISION: SECRETO en el diff.") 'revision: secreto en el diff'
    Assert-Igual 'bloquea' (Resolve-ResultadoRevision 2 'REVISION: BLOQUEA | revisor x') 'revision: BLOQUEA normal'
    Assert-Igual 'bloquea' (Resolve-ResultadoRevision 2) 'revision: BLOQUEA sin salida'
    Assert-Igual 'sinveredicto' (Resolve-ResultadoRevision 2 'REVISION: BLOQUEA | sin veredicto | revisor revisor | entrada 1, salida 2') 'revision: sin veredicto'

    # --- Revision sin veredicto: BLOQUEA con motivo visible en la cola y en el aviso, y no se publica
    $cfg = @{ Revision = @{ a = 2 }; SalidaRevision = 'REVISION: BLOQUEA | sin veredicto | revisor revisor | entrada 1, salida 2' }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) $cfg
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'sin veredicto: parada'
    Assert-Igual $true ((Get-Content -LiteralPath $e.Ruta -Raw) -match 'revision sin veredicto') 'sin veredicto: el motivo queda en la cola'
    Assert-Igual $true (@($global:avisos | Where-Object { $_ -like '*sin veredicto*' }).Count -ge 1) 'sin veredicto: el aviso lo dice'
    Assert-Igual $false ($global:bitacora -contains 'publicar:a') 'sin veredicto: no se publica'
    Assert-Igual 'en PR' (Get-EstadoDe $e.Ruta 'b') 'sin veredicto: cuenta como un fallo, la siguiente sigue'

    # --- Un fallo y luego exito: sigue
    $cfg = @{ Ejecutar = @{ a = @{ Codigo = 1; Salida = 'TAREA: FALLO'; Registro = '' } } }
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) $cfg
    Assert-Igual 0 $e.Fin.Codigo 'un fallo no detiene el bucle'
    Assert-Igual 'en PR' (Get-EstadoDe $e.Ruta 'b') 'tras un fallo sigue con la siguiente'

    # --- Revision BLOQUEA: no publica
    $e = Start-Escenario @((Get-Fila 'a')) @{ Revision = @{ a = 2 } }
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'bloquea: tarea parada'
    Assert-Igual $false ($global:bitacora -contains 'publicar:a') 'bloquea: no se publica'
    $e = Start-Escenario @((Get-Fila 'a')) @{ Revision = @{ a = 1 } }
    Assert-Igual $listaRevision (Get-EstadoDe $e.Ruta 'a') 'revision con fallo: queda lista para revision'
    Assert-Igual $false ($global:bitacora -contains 'publicar:a') 'revision con fallo: no se publica'
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) @{ Revision = @{ a = 3 } }
    Assert-Igual 3 $e.Fin.Codigo 'limite de la revision: codigo 3'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') 'limite de la revision: no toma otra'

    # --- Fallo al publicar, fallo del commit y excepciones: nunca "en curso"
    $e = Start-Escenario @((Get-Fila 'a')) @{ FalloPublicar = @('a') }
    Assert-Igual $listaRevision (Get-EstadoDe $e.Ruta 'a') 'publicar falla: queda revisada sin PR'
    $e = Start-Escenario @((Get-Fila 'a')) @{ FalloCommit = @('a') }
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'commit falla: parada, no en curso'
    $e = Start-Escenario @((Get-Fila 'a')) @{ Ejecutar = @{ a = { throw 'boom' } } }
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'excepcion: parada, no en curso'

    # --- Secreto en la ficha: no se ejecuta nada
    $e = Start-Escenario @((Get-Fila 'a')) @{ Secreto = @('a') }
    Assert-Igual 'parada' (Get-EstadoDe $e.Ruta 'a') 'secreto en la ficha: parada'
    Assert-Igual 0 @($global:bitacora).Count 'secreto en la ficha: no se llama a Codex'

    # --- PARAR y tiempo
    $e = Start-Escenario @((Get-Fila 'a')) @{ Parar = $true }
    Assert-Igual 0 $e.Fin.Resultados.Count 'PARAR: no toma nada'
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'a') 'PARAR: la tarea sigue pendiente'
    $reloj = @{ n = 0 }
    $ahora = { $reloj.n++; [datetime]'2026-12-06T02:00:00' + [TimeSpan]::FromMinutes(($reloj.n - 1) * 100) }.GetNewClosure()
    $e = Start-Escenario @((Get-Fila 'a'), (Get-Fila 'b')) @{ Ahora = $ahora } 3 120
    Assert-Igual 'pendiente' (Get-EstadoDe $e.Ruta 'b') 'tiempo: no empieza una tarea sin tiempo'
    Assert-Igual 'tiempo maximo de la corrida' $e.Fin.Motivo 'tiempo: motivo'
    Assert-Igual $listaRevision (Get-EstadoDe $e.Ruta 'a') 'tiempo: sin tiempo para revisar queda lista para revision'
    Assert-Igual $false ($global:bitacora -contains 'revisar:a') 'tiempo: no empieza a revisar sin tiempo'
    Assert-Igual 0 $e.Fin.Codigo 'tiempo: no cuenta como fallo'

    # --- Una cola que falla al tomar avisa y no deja la corrida en silencio
    $global:avisos = @(); $global:bitacora = @()
    $malos = New-PasosFalsos (New-ColaPrueba @((Get-Fila 'a'))) @{}
    $malos.Tomar = { throw 'cola rota' }
    $fin = Invoke-BucleTareas -Dueno codex -MaxTareas 3 -MaxMinutos 120 -Pasos $malos
    Assert-Igual 2 $fin.Codigo 'cola rota: codigo 2'
    Assert-Igual $true (@($global:avisos | Where-Object { $_ -like 'alerta|*error al leer*' }).Count -eq 1) 'cola rota: avisa con alerta'

    # --- Los avisos no llevan rutas ni secretos, aunque lo que devuelven los pasos si las lleve
    $global:avisos = @(); $global:bitacora = @()
    $sucio = New-PasosFalsos (New-ColaPrueba @((Get-Fila 'a'), (Get-Fila 'b'))) @{}
    $sucio.Ejecutar = { param($t, $m) @{ Codigo = 0; Salida = "TAREA x: LISTA`nC:\Users\alguien\repo\a.ts diff --git a/x b/x`n+const k = 'sk_live_abcdefghijkl1234'"; Registro = 'C:\logs\x.log' } }
    $sucio.Publicar = { param($t) @{ Codigo = 0; Salida = "C:\Users\alguien\x diff --git a/x b/x`nPR: 77`nPUBLICADA" } }
    $sucio.Revisar = { param($t) if ($t.Id -ceq 'b') { @{ Codigo = 2; Salida = 'C:\Users\alguien\informe.md' } } else { @{ Codigo = 0; Salida = '' } } }
    Invoke-BucleTareas -Dueno codex -MaxTareas 3 -MaxMinutos 120 -Pasos $sucio | Out-Null
    $todos = $global:avisos -join "`n"
    Assert-Igual $true ($todos -match 'PR #77') 'los avisos si dicen el numero de PR'
    Assert-Igual $false ($todos -match '[A-Za-z]:\\|/c/Users|\.log|diff --git|sk_live|alguien') 'avisos sin rutas, diffs ni secretos'

    # --- Cola real: una tarea ya en curso no se vuelve a tomar
    $e = Start-Escenario @((Get-Fila 'a' 'codex' 'no' 'en curso'), (Get-Fila 'b')) @{}
    Assert-Igual 'en curso' (Get-EstadoDe $e.Ruta 'a') 'una tarea en curso no se toca'

    # --- Los scripts: -Simular, -Unir y la impresion de comandos
    $salida = & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'bucle-codex.ps1') -Unir
    Assert-Igual 1 $LASTEXITCODE 'bucle-codex -Unir se detiene'
    Assert-Igual $true (($salida -join ' ') -match 'no une') 'bucle-codex -Unir lo explica'
    $tareasAntes = & $motor -NoProfile -Command "(Get-ScheduledTask -TaskName 'ArtRider-bucle-codex' -ErrorAction SilentlyContinue | Measure-Object).Count"
    $nocturno = & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'programar-nocturno.ps1') -Hora 03:15
    Assert-Igual 0 $LASTEXITCODE 'programar-nocturno sale bien'
    $texto = $nocturno -join "`n"
    Assert-Igual $true ($texto -match 'schtasks /Create' -and $texto -match 'Register-ScheduledTask' -and $texto -match 'schtasks /Delete' -and $texto -match 'Unregister-ScheduledTask' -and $texto -match '03:15') 'imprime programar y desprogramar'
    Assert-Igual $true ($texto -match 'NO SE REGISTRO NADA') 'avisa que no registra'
    $trLinea = ($nocturno | Where-Object { $_ -like 'schtasks /Create*' } | Select-Object -First 1)
    Assert-Igual $true ($trLinea.Length -gt 0 -and $trLinea.Length -lt 600) 'linea de schtasks presente'
    & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'programar-nocturno.ps1') -Hora 25:00 | Out-Null
    Assert-Igual 1 $LASTEXITCODE 'rechaza una hora invalida'
    & $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'programar-nocturno.ps1') -Hora 2:00 | Out-Null
    Assert-Igual 1 $LASTEXITCODE 'rechaza una hora sin cero inicial'
    $tareas = & $motor -NoProfile -Command "(Get-ScheduledTask -TaskName 'ArtRider-bucle-codex' -ErrorAction SilentlyContinue | Measure-Object).Count"
    Assert-Igual $tareasAntes $tareas 'programar-nocturno no registra ni cambia ninguna tarea programada'
} finally {
    Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:fallos) { Write-Output "FALLOS: $($script:fallos)"; exit 1 }
Write-Output "OK (PowerShell $($PSVersionTable.PSVersion))"
exit 0
