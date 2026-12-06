# Pruebas del ciclo continuo: funciones puras y el bucle con pasos falsos. No llaman a modelos, a GitHub ni a Discord,
# y no tocan docs\COLA.md ni el estado real: todo va a una carpeta temporal.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-ciclo.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
. (Join-Path $Scripts 'lib\revision-funciones.ps1')
. (Join-Path $Scripts 'ciclo\plan-funciones.ps1')
. (Join-Path $Scripts 'ciclo\ciclo-funciones.ps1')
. (Join-Path $Scripts 'ciclo\ciclo-bucle.ps1')
. (Join-Path $Scripts 'lib\bucle-funciones.ps1')
$capas = @(Get-CapasDelicadas (Join-Path $Scripts 'tarea-codex.ps1'))

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ('ciclo-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $temporal 'docs\tareas') | Out-Null
$ahora0 = [datetime]'2026-12-07 10:00:00'

# ---------- Funciones puras ----------
Assert-Igual 30 (Get-EsperaLimiteMin 1) 'primer limite: 30 min'
Assert-Igual 60 (Get-EsperaLimiteMin 2) 'segundo limite: 60 min'
Assert-Igual 120 (Get-EsperaLimiteMin 3) 'tercero: 120 min'
Assert-Igual 300 (Get-EsperaLimiteMin 9) 'el tope es 300 min'
Assert-Igual 'True' (Test-SigueEnLimite $ahora0.AddMinutes(5).ToString('s') $ahora0) 'sigue en limite'
Assert-Igual 'False' (Test-SigueEnLimite $ahora0.AddMinutes(-5).ToString('s') $ahora0) 'el limite ya paso'
Assert-Igual 'False' (Test-SigueEnLimite '' $ahora0) 'sin limite'
Assert-Igual 'True' (Test-SigueEnLimite 'no-es-fecha' $ahora0) 'una fecha ilegible cuenta como limite (no se adivina)'

$st = New-EstadoCiclo; $st.UnidosHoy = 5; $st.FechaUnidos = '2026-12-06'
Update-ContadorDia $st $ahora0
Assert-Igual '0|2026-12-07' "$($st.UnidosHoy)|$($st.FechaUnidos)" 'otro dia, el contador vuelve a cero'
$st.UnidosHoy = 3; Update-ContadorDia $st $ahora0.AddHours(3)
Assert-Igual 3 $st.UnidosHoy 'el mismo dia, no se reinicia'

$rutaEstado = Join-Path $temporal 'estado.json'
$st.Parada = 'prueba'; $st.BloquesAnunciados = @('B01', 'B02'); Save-EstadoCiclo $rutaEstado $st
$leido = Read-EstadoCiclo $rutaEstado
Assert-Igual 'prueba|2|3' "$($leido.Parada)|$(@($leido.BloquesAnunciados).Count)|$($leido.UnidosHoy)" 'el estado se guarda y se lee'
[IO.File]::WriteAllText($rutaEstado, '{ no es json', $script:Utf8SinBom)
Assert-Igual 'True' ((Read-EstadoCiclo $rutaEstado).Parada -match 'ilegible') 'un estado ilegible deja el ciclo parado'
Assert-Igual '' (Read-EstadoCiclo (Join-Path $temporal 'no-existe.json')).Parada 'sin archivo: estado nuevo sin parada'

# Archivos que nunca se unen solos.
foreach ($ruta in 'scripts/cola.ps1', '.claude/settings.json', '.codex/config.toml', '.github/workflows/x.yml', 'artrider-mobile/package.json', 'artrider-mobile/pnpm-lock.yaml', 'CLAUDE.md', 'docs/DECISIONES.md', 'docs/PLAN.md', 'docs/tareas/x.md', 'docs/propuestas/y.md', 'docs/COLA.md', 'artrider-mobile/eas.json', 'artrider-mobile/app.json', 'artrider-mobile/tsconfig.json', 'artrider-mobile/package-lock.json', '.npmrc', 'artrider-mobile/.env.local', 'supabase/functions/a.ts', 'art-rider/app/page.tsx', 'docs/sql/x.sql', 'artrider-mobile/src/services/catalogService.ts', 'artrider-mobile/.env', 'artrider-mobile/eslint.config.js', 'artrider-mobile/eslint-suppressions.json', '.gitignore', '.husky/pre-commit', 'patches/x.patch', 'artrider-mobile/playwright.config.ts') {
    Assert-Igual 'True' (Test-ArchivoNoUnible $ruta $capas) "no se une solo: $ruta"
}
foreach ($ruta in 'artrider-mobile/src/screens/chat/ChatScreen.tsx', 'artrider-mobile/tests/visual/publico.spec.ts', 'artrider-mobile/src/config.environment.ts', 'docs/guia.md') {
    Assert-Igual 'False' (Test-ArchivoNoUnible $ruta $capas) "si se puede unir solo: $ruta"
}

Assert-Igual 'True' (Test-ArchivosEnAlcance @('a/b/c.ts') @('a/b')) 'dentro del alcance'
Assert-Igual 'False' (Test-ArchivosEnAlcance @('a/bc/c.ts') @('a/b')) 'a/bc no esta dentro de a/b'
Assert-Igual 'False' (Test-ArchivosEnAlcance @('a/b/c.ts') $null) 'sin alcance: no'
$prs = @([pscustomobject]@{ number = 1; isCrossRepository = $false; baseRefName = 'main'; headRefOid = ('a' * 40) },
    [pscustomobject]@{ number = 2; isCrossRepository = $true; baseRefName = 'develop'; headRefOid = ('a' * 40) },
    [pscustomobject]@{ number = 3; isCrossRepository = $false; baseRefName = 'develop'; headRefOid = ('b' * 40) },
    [pscustomobject]@{ number = 4; isCrossRepository = $false; baseRefName = 'develop'; headRefOid = ('a' * 40) })
Assert-Igual 4 (Select-PrPropio $prs ('a' * 40)).number 'solo vale el PR propio, a develop y con el mismo SHA'
Assert-Igual 'True' ($null -eq (Select-PrPropio $prs ('c' * 40))) 'ningun PR con otro SHA'
Assert-Igual 'True' ($null -eq (Select-PrPropio $prs '')) 'sin SHA no hay PR'
Assert-Igual 'True' ($null -eq (Select-PrPropio @($prs[0]) ('a' * 40))) 'un PR hacia main no vale'

# Espera hasta el proximo limite: minimo 60 s, tope 3600 s, por defecto sin limites.
$e = New-EstadoCiclo
Assert-Igual 1234 (Get-EsperaSeg $e $ahora0 1234) 'sin limites: la espera por defecto'
$e.ReanudarCodex = $ahora0.AddSeconds(10).ToString('s')
Assert-Igual 60 (Get-EsperaSeg $e $ahora0 1234) 'minimo 60 s'
$e.ReanudarCodex = $ahora0.AddHours(5).ToString('s'); $e.ReanudarClaude = $ahora0.AddMinutes(20).ToString('s')
Assert-Igual 1200 (Get-EsperaSeg $e $ahora0 1234) 'toma el limite mas cercano'
$e.ReanudarClaude = ''; Assert-Igual 3600 (Get-EsperaSeg $e $ahora0 1234) 'tope de 3600 s'

# Informe LIMPIO ligado al commit exacto.
$shaA = 'a' * 40; $shaB = 'b' * 40
$inf = "## Revision`n- nada`nVerificacion: OK`nCommit: $shaA`nRevisor: revisor`nVEREDICTO: LIMPIO`n"
Assert-Igual 'True' (Test-InformeLimpioDelCommit $inf $shaA) 'informe limpio del mismo commit'
Assert-Igual 'False' (Test-InformeLimpioDelCommit $inf $shaB) 'informe de otro commit no vale'
Assert-Igual 'False' (Test-InformeLimpioDelCommit ($inf -replace 'LIMPIO', 'BLOQUEA') $shaA) 'informe que bloquea no vale'
Assert-Igual 'False' (Test-InformeLimpioDelCommit ($inf -replace 'Commit: a+', 'Commit: corto') $shaA) 'sin sha completo no vale'
Assert-Igual 'False' (Test-InformeLimpioDelCommit $inf '') 'sin sha local no vale'

# Condiciones de union: todo bien y cada condicion rota por separado.
function New-Ctx([hashtable]$Cambios = @{}) {
    $c = @{ Unir = $true; Parar = $false; PrCoincide = $true; VeredictoLimpio = $true; VerificarOk = $true; Dueno = 'codex'; Delicado = 'no'; DelicadoFicha = 'no'; Revisor = 'revisor'; Riesgo = 'bajo'
        Archivos = @('artrider-mobile/src/screens/chat/ChatScreen.tsx'); Alcance = @('artrider-mobile/src/screens/chat'); DiffLineas = 10; LimiteDiff = 20; Secreto = $false; DevelopSano = $true
        UnidosHoy = 0; MaxUnidosDia = 6; UnidosCorrida = 0; MaxUnidosCorrida = 3; Capas = $capas }
    foreach ($k in $Cambios.Keys) { $c[$k] = $Cambios[$k] }
    return [pscustomobject]$c
}
Assert-Igual 'True' (Test-CondicionesUnion (New-Ctx)).Ok 'todo cumplido: se une'
$rotas = @{
    'PR no coincide' = @{ PrCoincide = $false }; 'fuera de alcance' = @{ Archivos = @('artrider-mobile/src/otro/X.tsx') }; 'sin alcance' = @{ Alcance = @() }; 'sin capas' = @{ Capas = @() }
    'bandera apagada' = @{ Unir = $false }; 'PARAR' = @{ Parar = $true }; 'sin veredicto' = @{ VeredictoLimpio = $false }
    'verificar rojo' = @{ VerificarOk = $false }; 'dueno emilio' = @{ Dueno = 'emilio' }; 'dueno claude' = @{ Dueno = 'claude' }; 'ficha delicada' = @{ DelicadoFicha = 'si' }; 'ficha sin campo' = @{ DelicadoFicha = '' }; 'sin revisor' = @{ Revisor = '' }; 'revisor igual al dueno' = @{ Revisor = 'codex' }; 'delicada' = @{ Delicado = 'si' }
    'riesgo medio' = @{ Riesgo = 'medio' }; 'sin riesgo' = @{ Riesgo = '' }; 'archivo de scripts' = @{ Archivos = @('scripts/x.ps1') }
    'sin archivos' = @{ Archivos = @() }; 'diff excedido' = @{ DiffLineas = 21 }; 'sin limite en la ficha' = @{ LimiteDiff = 0 }
    'secreto' = @{ Secreto = $true }; 'develop rojo' = @{ DevelopSano = $false }; 'tope del dia' = @{ UnidosHoy = 6 }; 'tope de la corrida' = @{ UnidosCorrida = 3 }
}
foreach ($k in $rotas.Keys) { Assert-Igual 'False' (Test-CondicionesUnion (New-Ctx $rotas[$k])).Ok "no se une: $k" }
Assert-Igual 'True' (Test-CondicionesUnion (New-Ctx @{ DiffLineas = 20 })).Ok 'diff justo en el limite: se une'

Assert-Igual 12 (Get-LineasDiff @("3`t4`tf.ts", "2`t3`tg.ts")) 'suma lineas agregadas y quitadas'
Assert-Igual 9999 (Get-LineasDiff @("-`t-`timg.png")) 'un binario cuenta como todo el limite'
Assert-Igual 40 (Get-LimiteDiffFicha "Limite de diff: 40`n") 'lee el limite de la ficha'
Assert-Igual 0 (Get-LimiteDiffFicha 'sin campo') 'sin campo: 0 (no se une)'
Assert-Igual 48902 (Get-TokensCodexLog "x`ntokens used`n48,902`n") 'tokens de Codex con separador'
Assert-Igual 43273 (Get-TokensCodexLog "tokens used 48.902`nluego`ntokens used: 43,273") 'toma el ultimo y limpia separadores'
Assert-Igual 0 (Get-TokensCodexLog 'nada') 'sin dato: 0'

$csv = Join-Path $temporal 'consumo.csv'
Add-ConsumoCiclo $csv 'tarea uno' 'codex' 'tarea' 100 20 3.26 $ahora0
Add-ConsumoCiclo $csv 'tarea uno' 'claude' 'revision' 50 5 1 $ahora0
Assert-Igual 3 @([IO.File]::ReadAllLines($csv)).Count 'el consumo tiene cabecera y dos filas'
Assert-Igual 'True' ((Get-ResumenConsumo $csv) -join '|' -match 'codex: entrada 100, salida 20') 'resumen por dueno'

# Filas huerfanas tras un reinicio.
$f = @([pscustomobject]@{ Id = 'a'; Estado = 'en curso'; Dueno = 'codex' }, [pscustomobject]@{ Id = 'b'; Estado = 'en curso'; Dueno = 'claude' }, [pscustomobject]@{ Id = 'c'; Estado = 'pendiente'; Dueno = 'codex' })
Assert-Igual 'a' (@(Find-FilasHuerfanas $f $null $ahora0 { $true }).Id -join ',') 'sin latido: la fila de codex en curso es huerfana, la de claude no'
$lat = [pscustomobject]@{ Pid = 1; Hora = $ahora0.AddMinutes(-2).ToString('s') }
Assert-Igual 0 @(Find-FilasHuerfanas $f $lat $ahora0 { $true }).Count 'latido reciente y proceso vivo: nada es huerfano'
Assert-Igual 1 @(Find-FilasHuerfanas $f $lat $ahora0 { $false }).Count 'latido reciente pero proceso muerto: huerfana'
$lat.Hora = $ahora0.AddMinutes(-30).ToString('s')
Assert-Igual 1 @(Find-FilasHuerfanas $f $lat $ahora0 { $true }).Count 'latido viejo (suspension): huerfana aunque el PID exista'

# Dependencias y cierre de bloque.
function New-FichaPrueba([string]$Id, [string]$Depende) {
    [IO.File]::WriteAllText((Join-Path $temporal "docs\tareas\$Id.md"), "# Tarea $Id`nDepende de: $Depende`nAlcance: artrider-mobile/src/$Id`n", $script:Utf8SinBom)
}
function New-Fila([string]$Id, [string]$Estado, [string]$Notas = 'bloque B01') {
    [pscustomobject]@{ Id = $Id; Tarea = "docs/tareas/$Id.md"; Dueno = 'codex'; Delicado = 'no'; Estado = $Estado; Rama = "chore/$Id"; Notas = $Notas; Indice = 0 }
}
New-FichaPrueba 'p1' 'ninguna'; New-FichaPrueba 'p2' 'p1'; New-FichaPrueba 'p3' 'p1, p2'; New-FichaPrueba 'p4' 'no-existe'
$filas = @((New-Fila 'p1' 'hecha'), (New-Fila 'p2' 'pendiente'), (New-Fila 'p3' 'pendiente'), (New-Fila 'p4' 'pendiente'))
Assert-Igual 'p3,p4' ((Get-IdsNoElegibles $filas $temporal) -join ',') 'p2 esta libre (p1 hecha); p3 espera a p2; p4 depende de algo que no existe'
Assert-Igual 'False' (Test-BloqueCerrado $filas 'B01') 'bloque con pendientes: abierto'
Assert-Igual 'True' (Test-BloqueCerrado @((New-Fila 'p1' 'hecha'), (New-Fila 'p2' 'hecha')) 'B01') 'todas hechas: cerrado'
Assert-Igual 'False' (Test-BloqueCerrado $filas 'B09') 'un bloque sin filas no esta cerrado'

# ---------- El bucle con pasos falsos ----------
# Mundo falso: reloj, cola en memoria y registro de llamadas. Cada prueba arma el suyo.
function New-Mundo([object[]]$Filas, [hashtable]$Opciones = @{}) {
    $w = @{ T = $ahora0; Filas = [System.Collections.ArrayList]@($Filas); Avisos = @(); Ejecutadas = @(); Unidas = @(); Dormidas = 0; Planificadas = 0
        Sano = $true; Reversion = $false; Parar = $false; Activo = $true; Resultados = @{}; ResultadoPorDefecto = 'pr'; MinutosPorTarea = 2; Latido = $null }
    foreach ($k in $Opciones.Keys) { $w[$k] = $Opciones[$k] }
    return $w
}
function New-Pasos($W) {
    $LR = $script:EstadosCola[2]
    return @{
        Ahora = { $W.T }.GetNewClosure()
        Dormir = { param($s) $W.Dormidas++; $W.T = $W.T.AddSeconds($s) }.GetNewClosure()
        Parar = { $W.Parar }.GetNewClosure()
        Activo = { $W.Activo }.GetNewClosure()
        Filas = { @($W.Filas | ForEach-Object { $_ }) }.GetNewClosure()
        Tomar = { param($excluir)
            $t = $W.Filas | Where-Object { $_.Estado -ceq 'pendiente' -and $_.Dueno -ceq 'codex' -and $excluir -cnotcontains $_.Id } | Select-Object -First 1
            if ($t) { $t.Estado = 'en curso'; $t } }.GetNewClosure()
        Ejecutar = { param($t)
            $W.Ejecutadas += $t.Id; $W.T = $W.T.AddMinutes($W.MinutosPorTarea)
            $tipo = if ($W.Resultados.ContainsKey($t.Id)) { $W.Resultados[$t.Id] } else { $W.ResultadoPorDefecto }
            $nota = ''
            if ($tipo -ceq 'pr' -and $W.ClaudeHasta -and $W.T -lt $W.ClaudeHasta) { $tipo = 'limite-claude' }
            if ($tipo -ceq 'limite-claude') { $tipo = 'limite'; $nota = 'limite de uso de Claude en la revision'; $t.Estado = $LR }
            elseif ($tipo -ceq 'pr') { $t.Estado = 'en PR' } elseif ($tipo -ceq 'limite') { $t.Estado = 'parada' } else { $t.Estado = 'parada' }
            [pscustomobject]@{ Id = $t.Id; Tipo = $tipo; Estado = $t.Estado; Nota = $nota; Pr = '1' } }.GetNewClosure()
        Retomar = { param($t) $t.Estado = 'en PR'; [pscustomobject]@{ Id = $t.Id; Tipo = 'pr'; Estado = 'en PR'; Nota = ''; Pr = '1' } }.GetNewClosure()
        EvaluarUnion = { param($t) @{ Pr = '7'; Ctx = @{ PrCoincide = $true; DelicadoFicha = 'no'; Revisor = 'revisor'; VeredictoLimpio = $true; VerificarOk = $true; Dueno = $t.Dueno; Delicado = $t.Delicado; Riesgo = 'bajo'
            Archivos = @('artrider-mobile/src/x.tsx'); Alcance = @('artrider-mobile/src'); DiffLineas = 5; LimiteDiff = 20; Secreto = $false } } }.GetNewClosure()
        Unir = { param($t, $info) $W.Unidas += $t.Id; @{ Unido = $true; Motivo = '' } }.GetNewClosure()
        DevelopSano = { $W.Sano }.GetNewClosure()
        HayReversion = { $W.Reversion }.GetNewClosure()
        Actualizar = { param($id, $estado, $notas) $f = $W.Filas | Where-Object { $_.Id -ceq $id }; if ($f) { $f.Estado = $estado; $f.Notas = "$($f.Notas.Split(';')[0]); $notas" } }.GetNewClosure()
        Planificar = { param($e) $W.Planificadas++; @{ Creadas = 0 } }.GetNewClosure()
        Avisar = { param($m, $n) $W.Avisos += "${n}: $m" }.GetNewClosure()
        Consumo = { param($t, $r, $fase) }.GetNewClosure()
        Latido = { param($t, $p) $W.Latido = "$t/$p" }.GetNewClosure()
        LeerLatido = { $null }.GetNewClosure()
        ProcesoVivo = { param($p) $false }.GetNewClosure()
    }
}
function New-Parametros([hashtable]$Cambios = @{}) {
    $p = @{ RutaEstado = (Join-Path $temporal ('est-' + [Guid]::NewGuid().ToString('N') + '.json')); RaizFichas = $temporal; Unir = $true; MaxUnidosDia = 6; MaxUnidosCorrida = 3
        MaxFallosSeguidos = 3; MaxMinutos = 600; MaxTareas = 0; EsperaSinTrabajoSeg = 1200; MaxListasRevision = 3; Capas = $capas; PidPropio = 4242 }
    foreach ($k in $Cambios.Keys) { $p[$k] = $Cambios[$k] }
    return $p
}
function Get-Avisos($W, [string]$Nivel) { @($W.Avisos | Where-Object { $_ -like "${Nivel}:*" }) }

# 1. Cola vacia y sin bloques: espera sin gastar, avisa una sola vez y termina por tiempo.
$w = New-Mundo @()
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 100 }) (New-Pasos $w)
Assert-Igual 'tiempo maximo de la corrida' $r.Motivo '1: sin trabajo termina por tiempo'
Assert-Igual 0 $w.Ejecutadas.Count '1: no ejecuta nada'
Assert-Igual 1 (Get-Avisos $w 'info').Count '1: avisa una sola vez que espera'
Assert-Igual 'True' ($w.Planificadas -gt 0) '1: intento planificar'
Assert-Igual 'True' ($w.Dormidas -gt 1) '1: durmio entre intentos'

# 2. Dos tareas encadenadas: se unen de una en una, en orden, y el bloque se anuncia una vez.
New-FichaPrueba 't1' 'ninguna'; New-FichaPrueba 't2' 't1'
$w = New-Mundo @((New-Fila 't2' 'pendiente'), (New-Fila 't1' 'pendiente'))
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 't1,t2' ($w.Ejecutadas -join ',') '2: respeta la dependencia (t1 antes que t2 aunque t2 va primero en la cola)'
Assert-Igual 't1,t2' ($w.Unidas -join ',') '2: une en orden'
Assert-Igual 2 $r.Unidos '2: dos unidas'
Assert-Igual 'hecha|hecha' (($w.Filas | ForEach-Object { $_.Estado }) -join '|') '2: ambas hechas'
Assert-Igual 1 @(Get-Avisos $w 'info' | Where-Object { $_ -match 'Bloque B01 cerrado' }).Count '2: el cierre del bloque se avisa una vez'

# 3. Union apagada: produce hasta el tope de pendientes y espera; nunca une.
$w = New-Mundo @(1..6 | ForEach-Object { New-FichaPrueba "u$_" 'ninguna'; New-Fila "u$_" 'pendiente' })
$r = Invoke-CicloContinuo (New-Parametros @{ Unir = $false; MaxMinutos = 120 }) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '3: con la union apagada solo produce 3 y espera'
Assert-Igual 0 $w.Unidas.Count '3: no une nada'

# 4. Tres fallos seguidos: parada.
$w = New-Mundo @(1..5 | ForEach-Object { New-FichaPrueba "f$_" 'ninguna'; New-Fila "f$_" 'pendiente' }) @{ ResultadoPorDefecto = 'fallo' }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '4: se detiene a la tercera'
Assert-Igual 2 $r.Codigo '4: codigo 2'
Assert-Igual 1 (Get-Avisos $w 'parada').Count '4: aviso de parada'
# El estado de parada persiste: un nuevo arranque con el mismo estado no toma nada.
$w2 = New-Mundo @(New-Fila 'g1' 'pendiente'); New-FichaPrueba 'g1' 'ninguna'
$p4 = New-Parametros; $e4 = New-EstadoCiclo; $e4.Parada = 'prueba'; Save-EstadoCiclo $p4.RutaEstado $e4
$r = Invoke-CicloContinuo $p4 (New-Pasos $w2)
Assert-Igual 0 $w2.Ejecutadas.Count '4: con una parada guardada no se toma nada'
Assert-Igual 2 $r.Codigo '4: y el codigo es 2'

# 4b. Una union que falla cuenta como fallo seguido y detiene el ciclo al tope.
$w = New-Mundo @(1..5 | ForEach-Object { New-FichaPrueba "k$_" 'ninguna'; New-Fila "k$_" 'en PR' })
$p = New-Pasos $w
$p.Unir = { param($t, $info) @{ Unido = $false; Motivo = 'prueba' } }.GetNewClosure()
$r = Invoke-CicloContinuo (New-Parametros) $p
Assert-Igual 2 $r.Codigo '4b: tres uniones fallidas seguidas detienen el ciclo'
Assert-Igual 0 $w.Unidas.Count '4b: nada se une'

# 5. Un exito reinicia los fallos seguidos.
New-FichaPrueba 'h1' 'ninguna'; New-FichaPrueba 'h2' 'ninguna'; New-FichaPrueba 'h3' 'ninguna'; New-FichaPrueba 'h4' 'ninguna'; New-FichaPrueba 'h5' 'ninguna'
$w = New-Mundo @('h1', 'h2', 'h3', 'h4', 'h5' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ Resultados = @{ h1 = 'fallo'; h2 = 'bloquea'; h4 = 'fallo'; h5 = 'fallo' } }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 5 $w.Ejecutadas.Count '5: h3 (PR unida) reinicia la cuenta, asi que h4 y h5 no completan 3 seguidos'
Assert-Igual 0 $r.Codigo '5: sin parada'

# 5b. Tres resultados de tiempo agotado seguidos cuentan como fallos y paran el ciclo.
foreach ($n in 'm1', 'm2', 'm3', 'm4') { New-FichaPrueba $n 'ninguna' }
$w = New-Mundo @('m1', 'm2', 'm3', 'm4' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ ResultadoPorDefecto = 'tiempo' }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '5b: tres tiempos agotados seguidos detienen el ciclo'

New-FichaPrueba 'r1' 'ninguna'; New-FichaPrueba 'r2' 'ninguna'
$w = New-Mundo @((New-Fila 'r1' 'pendiente'), (New-Fila 'r2' 'pendiente'))
$p = New-Pasos $w
$w.Sano = $true
$unirOriginal = $p.Unir
$p.Unir = { param($t, $info) $W.Unidas += $t.Id; $W.Sano = $false; @{ Unido = $true; Motivo = '' } }.GetNewClosure()
$r = Invoke-CicloContinuo (New-Parametros) $p
Assert-Igual 'r1' ($w.Unidas -join ',') '6: une una y se detiene'
Assert-Igual 2 $r.Codigo '6: codigo 2'
Assert-Igual 'True' ((Get-Avisos $w 'parada' | Select-Object -First 1) -match 'rojo') '6: avisa develop en rojo'

# 7. Develop ya en rojo al empezar: no une nada.
$w = New-Mundo @((New-Fila 'r1' 'en PR')) @{ Sano = $false }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 30 }) (New-Pasos $w)
Assert-Igual 0 $w.Unidas.Count '7: develop rojo al empezar: no une'
Assert-Igual 'True' ((@($w.Filas)[0]).Notas -match 'no se une solo') '7: deja la razon en la fila'

# 8. Reversion detectada: parada.
$w = New-Mundo @((New-Fila 'r1' 'en PR')) @{ Reversion = $true }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 2 $r.Codigo '8: reversion detiene el ciclo'

# 9. Tarea rechazada o con secreto: parada a la primera.
$w = New-Mundo @((New-Fila 'r1' 'pendiente'), (New-Fila 'r2' 'pendiente')) @{ Resultados = @{ r1 = 'parada' } }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 1 $w.Ejecutadas.Count '9: a la primera parada no toma otra'
Assert-Igual 2 $r.Codigo '9: codigo 2'

# 10. Limite de uso de Codex: espera 30 min sin tomar nada, escala a 60 y se reanuda.
New-FichaPrueba 'l1' 'ninguna'; New-FichaPrueba 'l2' 'ninguna'; New-FichaPrueba 'l3' 'ninguna'
$w = New-Mundo @('l1', 'l2', 'l3' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ Resultados = @{ l1 = 'limite' } }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 600 }) (New-Pasos $w)
Assert-Igual 'l1,l2,l3' ($w.Ejecutadas -join ',') '10: tras el limite se reanuda con las siguientes'
Assert-Igual 'True' (@(Get-Avisos $w 'alerta' | Where-Object { $_ -match 'codex' }).Count -ge 1) '10: avisa el limite de codex'
Assert-Igual 'True' ($w.Dormidas -ge 1) '10: durmio mientras esperaba el cupo'

# 11. Limite de Claude: Codex sigue produciendo hasta 3 sin revisar y espera; nada se une.
$w = New-Mundo @(1..6 | ForEach-Object { New-FichaPrueba "c$_" 'ninguna'; New-Fila "c$_" 'pendiente' }) @{ ClaudeHasta = $ahora0.AddMinutes(40) }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 25 }) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '11: con Claude agotado, Codex produce 3 tareas sin revisar y espera'
Assert-Igual 0 $w.Unidas.Count '11: no une mientras Claude esta agotado'

# 12. Tope diario de uniones.
New-FichaPrueba 'd1' 'ninguna'; New-FichaPrueba 'd2' 'ninguna'; New-FichaPrueba 'd3' 'ninguna'
$w = New-Mundo @('d1', 'd2', 'd3' | ForEach-Object { New-Fila $_ 'pendiente' })
$r = Invoke-CicloContinuo (New-Parametros @{ MaxUnidosDia = 2; MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 2 $w.Unidas.Count '12: no une mas del tope diario'

# 13. Tope de la corrida.
$w = New-Mundo @('d1', 'd2', 'd3' | ForEach-Object { New-Fila $_ 'pendiente' })
$r = Invoke-CicloContinuo (New-Parametros @{ MaxUnidosCorrida = 1; MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 1 $w.Unidas.Count '13: no une mas del tope de la corrida'

# 14. PARAR y desactivar.
$w = New-Mundo @((New-Fila 'd1' 'pendiente')) @{ Parar = $true }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '14: con PARAR no toma nada'
$w = New-Mundo @((New-Fila 'd1' 'pendiente')) @{ Activo = $false }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '14: sin la bandera de activo no toma nada'

# 15. Reinicio: lo que quedo en curso sin ciclo vivo se para y se avisa; no se reintenta.
$w = New-Mundo @((New-Fila 'o1' 'en curso'), (New-Fila 'd1' 'pendiente')) @{ Parar = $true }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 'parada' (@($w.Filas | Where-Object { $_.Id -ceq 'o1' }))[0].Estado '15: la fila huerfana queda parada'
Assert-Igual 1 @(Get-Avisos $w 'alerta' | Where-Object { $_ -match 'o1' }).Count '15: se avisa'

# 16. Revision que quedo a medias por un limite de Claude: se retoma cuando Claude vuelve, sin repetir la tarea.
$w = New-Mundo @((New-Fila 'v1' 'pendiente')) @{}
$w.Filas[0].Estado = $script:EstadosCola[2]
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '16: no vuelve a ejecutar Codex'
Assert-Igual 'v1' ($w.Unidas -join ',') '16: la retoma, la revisa y la une'

# 17. Un PR en cola con un archivo que no se une solo se queda para Emilio.
$w = New-Mundo @((New-Fila 'n1' 'en PR'))
$p = New-Pasos $w
$p.EvaluarUnion = { param($t) @{ Pr = '9'; Ctx = @{ PrCoincide = $true; DelicadoFicha = 'no'; Revisor = 'revisor'; VeredictoLimpio = $true; VerificarOk = $true; Dueno = 'codex'; Delicado = 'no'; Riesgo = 'bajo'; Archivos = @('scripts/x.ps1'); Alcance = @('scripts'); DiffLineas = 3; LimiteDiff = 20; Secreto = $false } } }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 30 }) $p
Assert-Igual 0 $w.Unidas.Count '17: un archivo de scripts no se une solo'
Assert-Igual 'en PR' (@($w.Filas)[0]).Estado '17: la fila sigue en PR para Emilio'

# ---------- Step-EvaluarUnion, Step-VerificarConDevelop y Step-Unir con git, gh y los hijos simulados ----------
. (Join-Path $Scripts 'ciclo\ciclo-pasos.ps1')
$script:Respuestas = @()
$script:Llamadas = @()
function git { $global:LASTEXITCODE = 0; $l = "$args"; $script:Llamadas += "git $l"; foreach ($r in $script:Respuestas) { if ($r.Tipo -ceq 'git' -and $l -like "*$($r.Patron)*") { $global:LASTEXITCODE = $r.Codigo; return $r.Salida } }; return @() }
function gh { $global:LASTEXITCODE = 0; $l = "$args"; $script:Llamadas += "gh $l"; foreach ($r in $script:Respuestas) { if ($r.Tipo -ceq 'gh' -and $l -like "*$($r.Patron)*") { $global:LASTEXITCODE = $r.Codigo; return $r.Salida } }; return '' }
function powershell { $global:LASTEXITCODE = $script:CodigoVerificar; $script:Llamadas += 'powershell verificar'; return @() }
function Invoke-Hijo([string]$Script, [string[]]$Argumentos) { $script:Llamadas += "hijo $Script"; return @{ Codigo = $script:CodigoHijo; Salida = $script:SalidaHijo } }
function New-Resp([string]$Tipo, [string]$Patron, [int]$Codigo = 0, $Salida = @()) { [pscustomobject]@{ Tipo = $Tipo; Patron = $Patron; Codigo = $Codigo; Salida = $Salida } }

$shaPaso = 'c' * 40
$repoPaso = Join-Path $temporal 'repo'; $trabajosPaso = Join-Path $temporal 'trabajos'
$filaPaso = [pscustomobject]@{ Id = 'z1'; Tarea = 'docs/tareas/z1.md'; Dueno = 'codex'; Delicado = 'no'; Estado = 'en PR'; Rama = 'chore/z1'; Notas = ''; Indice = 0 }
New-Item -ItemType Directory -Force (Join-Path $repoPaso 'docs\tareas'), (Join-Path $repoPaso 'docs\informes-locales'), (Join-Path $trabajosPaso 'chore-z1') | Out-Null
$script:Ctx = @{ Repo = $repoPaso; Scripts = $Scripts; Trabajos = $trabajosPaso; ConEmulador = $false; RutaConsumo = (Join-Path $repoPaso 'docs\informes-locales\consumo.csv') }
function Set-FichaPaso([string]$Delicado = 'no') {
    [IO.File]::WriteAllText((Join-Path $repoPaso 'docs\tareas\z1.md'), "# Tarea z1`nImplementador: codex`nRiesgo: bajo`nDelicado: $Delicado`nAlcance: artrider-mobile/src/screens/chat`nLimite de diff: 20`n", $script:Utf8SinBom)
}
function Set-InformePaso([string]$Sha, [string]$Revisor = 'revisor') {
    [IO.File]::WriteAllText((Get-RutaInforme $repoPaso 'chore/z1'), "## Revision`nVerificacion: OK`nCommit: $Sha`nRevisor: $Revisor`nVEREDICTO: LIMPIO`n", $script:Utf8SinBom)
}
function Set-RespuestasPaso([string]$PrSha = $shaPaso, [int]$CodigoFetch = 0, [string]$Sucio = '') {
    $script:Llamadas = @()
    $json = "[{`"number`":7,`"headRefOid`":`"$PrSha`",`"isCrossRepository`":false,`"baseRefName`":`"develop`"}]"
    $script:Respuestas = @(
        (New-Resp 'git' 'rev-parse HEAD' 0 $shaPaso), (New-Resp 'gh' 'pr list' 0 $json), (New-Resp 'git' 'fetch' $CodigoFetch),
        (New-Resp 'git' 'name-only' 0 @('artrider-mobile/src/screens/chat/ChatScreen.tsx')), (New-Resp 'git' 'numstat' 0 @("3`t2`tartrider-mobile/src/screens/chat/ChatScreen.tsx")),
        (New-Resp 'git' 'status --porcelain' 0 $(if ($Sucio) { @($Sucio) } else { @() })), (New-Resp 'git' ' diff ' 0 @('+const a = 1;'))
    )
    $script:CodigoVerificar = 0
}
Set-FichaPaso; Set-InformePaso $shaPaso

# Valores por omisión: sin PR abierto no se evalúa nada y todo queda en el lado seguro.
Set-RespuestasPaso; $script:Respuestas = @((New-Resp 'git' 'rev-parse HEAD' 0 $shaPaso), (New-Resp 'gh' 'pr list' 0 '[]'))
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'False|True|False|' "$($i.Ctx.PrCoincide)|$($i.Ctx.Secreto)|$($i.Ctx.VerificarOk)|$($i.Pr)" 'EvaluarUnion sin PR: por omision, Secreto verdadero y VerificarOk falso'
Assert-Igual 'False' (Test-CondicionesUnion ([pscustomobject](@{ Unir = $true; Parar = $false; DevelopSano = $true; UnidosHoy = 0; MaxUnidosDia = 6; UnidosCorrida = 0; MaxUnidosCorrida = 3; Capas = $capas } + $i.Ctx))).Ok 'EvaluarUnion sin PR: no se une'

# El fetch falla: lo mismo, y no se verifica ni se une nada.
Set-RespuestasPaso -CodigoFetch 1
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'True|False' "$($i.Ctx.Secreto)|$($i.Ctx.VerificarOk)" 'EvaluarUnion con fetch fallido: Secreto verdadero y VerificarOk falso'
Assert-Igual 0 @($script:Llamadas | Where-Object { $_ -like 'powershell*' }).Count 'EvaluarUnion con fetch fallido: no se ejecuta verificar'

# El PR apunta a otro SHA: no es el evaluado.
Set-RespuestasPaso -PrSha ('d' * 40)
$i = Step-EvaluarUnion $filaPaso
Assert-Igual "False|" "$($i.Ctx.PrCoincide)|$($i.Pr)" 'EvaluarUnion con otro SHA en el PR: no coincide'

# Camino bueno: todo se llena y las condiciones dan Ok.
Set-RespuestasPaso
$i = Step-EvaluarUnion $filaPaso
Assert-Igual '7|True|True|False|revisor|no' "$($i.Pr)|$($i.Ctx.PrCoincide)|$($i.Ctx.VerificarOk)|$($i.Ctx.Secreto)|$($i.Ctx.Revisor)|$($i.Ctx.DelicadoFicha)" 'EvaluarUnion camino bueno'
$base = @{ Unir = $true; Parar = $false; DevelopSano = $true; UnidosHoy = 0; MaxUnidosDia = 6; UnidosCorrida = 0; MaxUnidosCorrida = 3; Capas = $capas }
Assert-Igual 'True' (Test-CondicionesUnion ([pscustomobject]($base + $i.Ctx))).Ok 'EvaluarUnion camino bueno: se une'
Assert-Igual 'True' (@($script:Llamadas | Where-Object { $_ -like '*merge --abort*' }).Count -eq 1) 'la union de prueba siempre se deshace'

# Informe de otro commit, o con el revisor igual al dueño, o ficha que no dice "no": no se une.
Set-InformePaso ('e' * 40); Set-RespuestasPaso
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'False' $i.Ctx.VeredictoLimpio 'informe de otro commit: no vale'
Set-InformePaso $shaPaso 'codex'; Set-RespuestasPaso
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'False' (Test-CondicionesUnion ([pscustomobject]($base + $i.Ctx))).Ok 'revisor igual al dueno: no se une'
Set-InformePaso $shaPaso; Set-FichaPaso 'si'; Set-RespuestasPaso
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'False' (Test-CondicionesUnion ([pscustomobject]($base + $i.Ctx))).Ok 'ficha delicada: no se une'
[IO.File]::WriteAllText((Join-Path $repoPaso 'docs\tareas\z1.md'), "# Tarea z1`nRiesgo: bajo`nAlcance: artrider-mobile/src/screens/chat`nLimite de diff: 20`n", $script:Utf8SinBom); Set-RespuestasPaso
$i = Step-EvaluarUnion $filaPaso
Assert-Igual 'False' (Test-CondicionesUnion ([pscustomobject]($base + $i.Ctx))).Ok 'ficha sin campo Delicado: no se une'
Set-FichaPaso

# Worktree con cambios: no se verifica y no se toca nada (ni merge, ni abort, ni reset).
Set-RespuestasPaso -Sucio ' M archivo.ts'
Assert-Igual 'False' (Step-VerificarConDevelop (Join-Path $trabajosPaso 'chore-z1')) 'worktree sucio: VerificarOk falso'
Assert-Igual 0 @($script:Llamadas | Where-Object { $_ -like '*merge*' -or $_ -like '*reset*' -or $_ -like 'powershell*' }).Count 'worktree sucio: no hay merge, abort, reset ni verificar'
# Verificar en rojo sobre la union: falso, y se deshace.
Set-RespuestasPaso; $script:CodigoVerificar = 1
Assert-Igual 'False' (Step-VerificarConDevelop (Join-Path $trabajosPaso 'chore-z1')) 'verificar rojo sobre la union: falso'
# Conflicto al fusionar con develop: falso sin verificar.
Set-RespuestasPaso; $script:Respuestas = @((New-Resp 'git' 'merge --no-commit' 1)) + $script:Respuestas
Assert-Igual 'False' (Step-VerificarConDevelop (Join-Path $trabajosPaso 'chore-z1')) 'conflicto con develop: falso'
Assert-Igual 0 @($script:Llamadas | Where-Object { $_ -like 'powershell*' }).Count 'conflicto: no se ejecuta verificar'

# Step-Unir: solo llama a unir-pr.ps1 si el PR sigue siendo el evaluado, y rechaza si cambia el SHA del PR o del worktree.
$infoPaso = @{ Pr = '7'; Sha = $shaPaso; Informe = 'x.md'; Worktree = (Join-Path $trabajosPaso 'chore-z1') }
function Set-VistaPaso([string]$HeadPr, [string]$Estado = 'OPEN', [string]$Base = 'develop', [string]$HeadLocal = $shaPaso) {
    $script:Llamadas = @(); $script:CodigoHijo = 0; $script:SalidaHijo = 'PR #7 unido a develop con squash.'
    $script:Respuestas = @((New-Resp 'gh' 'pr view' 0 "{`"headRefOid`":`"$HeadPr`",`"baseRefName`":`"$Base`",`"state`":`"$Estado`"}"), (New-Resp 'git' 'rev-parse HEAD' 0 $HeadLocal))
}
Set-VistaPaso $shaPaso
$u = Step-Unir $filaPaso $infoPaso
Assert-Igual 'True|1' "$($u.Unido)|$(@($script:Llamadas | Where-Object { $_ -like 'hijo unir-pr*' }).Count)" 'Step-Unir con todo igual: une'
Set-VistaPaso ('d' * 40)
$u = Step-Unir $filaPaso $infoPaso
Assert-Igual 'False|0' "$($u.Unido)|$(@($script:Llamadas | Where-Object { $_ -like 'hijo*' }).Count)" 'Step-Unir: cambio el SHA del PR, no une'
Set-VistaPaso $shaPaso -HeadLocal ('d' * 40)
$u = Step-Unir $filaPaso $infoPaso
Assert-Igual 'False|0' "$($u.Unido)|$(@($script:Llamadas | Where-Object { $_ -like 'hijo*' }).Count)" 'Step-Unir: cambio el SHA del worktree, no une'
Set-VistaPaso $shaPaso -Base 'main'
Assert-Igual 'False' (Step-Unir $filaPaso $infoPaso).Unido 'Step-Unir: base distinta de develop, no une'
Set-VistaPaso $shaPaso -Estado 'MERGED'
Assert-Igual 'False' (Step-Unir $filaPaso $infoPaso).Unido 'Step-Unir: PR no abierto, no une'
Set-VistaPaso $shaPaso; $infoSinSha = @{ Pr = '7'; Sha = ''; Informe = 'x.md'; Worktree = $infoPaso.Worktree }
Assert-Igual 'False' (Step-Unir $filaPaso $infoSinSha).Unido 'Step-Unir sin SHA evaluado, no une'
Set-VistaPaso $shaPaso; $script:CodigoHijo = 1; $script:SalidaHijo = 'NO SE UNE el PR #7: verificar.ps1 falla.'
Assert-Igual 'False' (Step-Unir $filaPaso $infoPaso).Unido 'Step-Unir: unir-pr.ps1 se niega, no cuenta como unido'

# Funciones puras nuevas.
Assert-Igual 'revisor' (Get-RevisorInforme "x`nRevisor: revisor`nVEREDICTO: LIMPIO") 'lee la linea Revisor'
Assert-Igual '' (Get-RevisorInforme "x`nVEREDICTO: LIMPIO") 'sin linea Revisor: vacio'

Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue
if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DEL CICLO: OK'; exit 0 }
Write-Output "PRUEBAS DEL CICLO: $($script:fallos) fallo(s)"
exit 1
