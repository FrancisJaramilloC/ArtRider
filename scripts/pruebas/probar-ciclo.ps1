# Pruebas del ciclo continuo (version sin union automatica): funciones puras y el bucle con pasos falsos. No llaman a modelos,
# a GitHub ni a Discord, y no tocan docs\COLA.md ni el estado real: todo va a una carpeta temporal.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-ciclo.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
. (Join-Path $Scripts 'lib\revision-funciones.ps1')
. (Join-Path $Scripts 'lib\bucle-funciones.ps1')
. (Join-Path $Scripts 'ciclo\plan-funciones.ps1')
. (Join-Path $Scripts 'ciclo\ciclo-funciones.ps1')
. (Join-Path $Scripts 'ciclo\ciclo-bucle.ps1')

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ('ciclo-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $temporal 'docs\tareas') | Out-Null
$ahora0 = [datetime]'2026-12-07 10:00:00'
$listaRev = $script:EstadosCola[2]

# ---------- Funciones puras ----------
Assert-Igual 30 (Get-EsperaLimiteMin 1) 'primer limite: 30 min'
Assert-Igual 60 (Get-EsperaLimiteMin 2) 'segundo limite: 60 min'
Assert-Igual 120 (Get-EsperaLimiteMin 3) 'tercero: 120 min'
Assert-Igual 300 (Get-EsperaLimiteMin 9) 'el tope es 300 min'
Assert-Igual 'True' (Test-SigueEnLimite $ahora0.AddMinutes(5).ToString('s') $ahora0) 'sigue en limite'
Assert-Igual 'False' (Test-SigueEnLimite $ahora0.AddMinutes(-5).ToString('s') $ahora0) 'el limite ya paso'
Assert-Igual 'False' (Test-SigueEnLimite '' $ahora0) 'sin limite'
Assert-Igual 'True' (Test-SigueEnLimite 'no-es-fecha' $ahora0) 'una fecha ilegible cuenta como limite (no se adivina)'

$st = New-EstadoCiclo
$rutaEstado = Join-Path $temporal 'estado.json'
$st.Parada = 'prueba'; $st.BloquesAnunciados = @('B01', 'B02'); Save-EstadoCiclo $rutaEstado $st
$leido = Read-EstadoCiclo $rutaEstado
Assert-Igual 'prueba|2' "$($leido.Parada)|$(@($leido.BloquesAnunciados).Count)" 'el estado se guarda y se lee'
[IO.File]::WriteAllText($rutaEstado, '{ no es json', $script:Utf8SinBom)
Assert-Igual 'True' ((Read-EstadoCiclo $rutaEstado).Parada -match 'ilegible') 'un estado ilegible deja el ciclo parado'
Assert-Igual '' (Read-EstadoCiclo (Join-Path $temporal 'no-existe.json')).Parada 'sin archivo: estado nuevo sin parada'

Assert-Igual 48902 (Get-TokensCodexLog "x`ntokens used`n48,902`n") 'tokens de Codex con separador'
Assert-Igual 43273 (Get-TokensCodexLog "tokens used 48.902`nluego`ntokens used: 43,273") 'toma el ultimo y limpia separadores'
Assert-Igual 0 (Get-TokensCodexLog 'nada') 'sin dato: 0'

$csv = Join-Path $temporal 'consumo.csv'
Add-ConsumoCiclo $csv 'tarea uno' 'codex' 'tarea' 100 20 3.26 $ahora0
Add-ConsumoCiclo $csv 'tarea uno' 'claude' 'revision' 50 5 1 $ahora0
Assert-Igual 3 @([IO.File]::ReadAllLines($csv)).Count 'el consumo tiene cabecera y dos filas'
Assert-Igual 'True' ((Get-ResumenConsumo $csv) -join '|' -match 'codex: entrada 100, salida 20') 'resumen por dueno'

# Espera hasta el proximo limite: minimo 60 s, tope 3600 s, por defecto sin limites.
$e = New-EstadoCiclo
Assert-Igual 1234 (Get-EsperaSeg $e $ahora0 1234) 'sin limites: la espera por defecto'
$e.ReanudarCodex = $ahora0.AddSeconds(10).ToString('s')
Assert-Igual 60 (Get-EsperaSeg $e $ahora0 1234) 'minimo 60 s'
$e.ReanudarCodex = $ahora0.AddHours(5).ToString('s'); $e.ReanudarClaude = $ahora0.AddMinutes(20).ToString('s')
Assert-Igual 1200 (Get-EsperaSeg $e $ahora0 1234) 'toma el limite mas cercano'
$e.ReanudarClaude = ''; Assert-Igual 3600 (Get-EsperaSeg $e $ahora0 1234) 'tope de 3600 s'

# Filas huerfanas tras un reinicio.
$f = @([pscustomobject]@{ Id = 'a'; Estado = 'en curso'; Dueno = 'codex' }, [pscustomobject]@{ Id = 'b'; Estado = 'en curso'; Dueno = 'claude' }, [pscustomobject]@{ Id = 'c'; Estado = 'pendiente'; Dueno = 'codex' })
Assert-Igual 'a' (@(Find-FilasHuerfanas $f $null $ahora0 { $true }).Id -join ',') 'sin latido: la fila de codex en curso es huerfana, la de claude no'
$lat = [pscustomobject]@{ Pid = 1; Hora = $ahora0.AddMinutes(-2).ToString('s') }
Assert-Igual 0 @(Find-FilasHuerfanas $f $lat $ahora0 { $true }).Count 'latido reciente y proceso vivo: nada es huerfano'
Assert-Igual 1 @(Find-FilasHuerfanas $f $lat $ahora0 { $false }).Count 'latido reciente pero proceso muerto: huerfana'
$lat.Hora = $ahora0.AddMinutes(-30).ToString('s')
Assert-Igual 1 @(Find-FilasHuerfanas $f $lat $ahora0 { $true }).Count 'latido viejo (suspension): huerfana aunque el PID exista'

# Dependencias y bloques.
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
Assert-Igual 'True' (Test-BloquePrListo @((New-Fila 'p1' 'hecha'), (New-Fila 'p2' 'en PR')) 'B01') 'hechas o en PR: listo para Emilio'
Assert-Igual 'False' (Test-BloquePrListo @((New-Fila 'p1' 'en PR'), (New-Fila 'p2' $listaRev)) 'B01') 'una lista para revision: aun no'
Assert-Igual 'False' (Test-BloquePrListo @((New-Fila 'p1' 'en PR'), (New-Fila 'p2' 'parada')) 'B01') 'una parada: aun no'
Assert-Igual 'False' (Test-BloquePrListo $filas 'B09') 'un bloque sin filas no esta listo'

# ---------- El bucle con pasos falsos ----------
# Mundo falso: reloj, cola en memoria y registro de llamadas. Cada prueba arma el suyo.
function New-Mundo([object[]]$Filas, [hashtable]$Opciones = @{}) {
    $w = @{ T = $ahora0; Filas = [System.Collections.ArrayList]@($Filas); Avisos = @(); Ejecutadas = @(); Retomadas = @(); Dormidas = 0; Planificadas = 0
        Parar = $false; Activo = $true; Resultados = @{}; ResultadoPorDefecto = 'pr'; MinutosPorTarea = 2; Latido = $null; ClaudeHasta = $null }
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
            elseif ($tipo -ceq 'pr') { $t.Estado = 'en PR' } else { $t.Estado = 'parada' }
            [pscustomobject]@{ Id = $t.Id; Tipo = $tipo; Estado = $t.Estado; Nota = $nota; Pr = '1' } }.GetNewClosure()
        Retomar = { param($t) $W.Retomadas += $t.Id; $t.Estado = 'en PR'; [pscustomobject]@{ Id = $t.Id; Tipo = 'pr'; Estado = 'en PR'; Nota = ''; Pr = '1' } }.GetNewClosure()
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
    $p = @{ RutaEstado = (Join-Path $temporal ('est-' + [Guid]::NewGuid().ToString('N') + '.json')); RaizFichas = $temporal
        MaxFallosSeguidos = 3; MaxMinutos = 600; MaxTareas = 0; EsperaSinTrabajoSeg = 1200; MaxListasRevision = 3; PidPropio = 4242 }
    foreach ($k in $Cambios.Keys) { $p[$k] = $Cambios[$k] }
    return $p
}
function Get-Avisos($W, [string]$Nivel) { @($W.Avisos | Where-Object { $_ -like "${Nivel}:*" }) }

# 0. Esta version no tiene vias de union.
foreach ($nombre in 'Step-Unir', 'Step-EvaluarUnion', 'Test-CondicionesUnion', 'Invoke-IntentoUnion') {
    Assert-Igual 'False' ([bool](Get-Command $nombre -ErrorAction SilentlyContinue)) "0: no existe $nombre"
}
# Ni una sola referencia a unir ni a fusionar en el codigo (los comentarios no cuentan) de los scripts del ciclo.
$codigoCiclo = @(Get-ChildItem (Join-Path $Scripts 'ciclo') -Filter '*.ps1' | ForEach-Object { $_.FullName }) + (Join-Path $Scripts 'ciclo-continuo.ps1')
foreach ($archivo in $codigoCiclo) {
    $lineasCodigo = @([IO.File]::ReadAllLines($archivo) | Where-Object { $_ -notmatch '^\s*#' })
    $hallazgos = @($lineasCodigo | Where-Object { $_ -match '(?i)unir-pr|pr\s+merge|gh\s+pr\s+(merge|close)|merge\s+--squash|push\s+origin' })
    Assert-Igual 0 $hallazgos.Count "0: sin via de union en $(Split-Path -Leaf $archivo)"
}
$pasoUnir = @((New-Pasos (New-Mundo @())).Keys | Where-Object { $_ -match 'Unir' })
Assert-Igual 0 $pasoUnir.Count '0: los pasos del ciclo no incluyen union'

# 1. Cola vacia y sin bloques: espera sin gastar, avisa una sola vez y termina por tiempo.
$w = New-Mundo @()
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 100 }) (New-Pasos $w)
Assert-Igual 'tiempo maximo de la corrida' $r.Motivo '1: sin trabajo termina por tiempo'
Assert-Igual 0 $w.Ejecutadas.Count '1: no ejecuta nada'
Assert-Igual 1 (Get-Avisos $w 'info').Count '1: avisa una sola vez que espera'
Assert-Igual 'True' ($w.Planificadas -gt 0) '1: intento planificar'
Assert-Igual 'True' ($w.Dormidas -gt 1) '1: durmio entre intentos'

# 2. Dos tareas encadenadas: la dependencia manda; sin union, t2 espera a que Emilio una t1. El PR listo se avisa una vez.
New-FichaPrueba 't1' 'ninguna'; New-FichaPrueba 't2' 't1'
$w = New-Mundo @((New-Fila 't2' 'pendiente'), (New-Fila 't1' 'pendiente'))
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 't1' ($w.Ejecutadas -join ',') '2: t2 depende de t1, que no queda hecha porque nadie la une: el ciclo no la salta'
Assert-Igual 'en PR|pendiente' ((@($w.Filas | Sort-Object Id) | ForEach-Object { $_.Estado }) -join '|') '2: t1 queda en PR y t2 espera'
Assert-Igual 1 @(Get-Avisos $w 'info' | Where-Object { $_ -match 'Tarea t1: PR' }).Count '2: el PR listo se avisa una vez'

# 3. Con tareas independientes produce hasta MaxListasRevision PR y espera a Emilio; nunca une.
$w = New-Mundo @(1..6 | ForEach-Object { New-FichaPrueba "u$_" 'ninguna'; New-Fila "u$_" 'pendiente' })
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 120 }) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '3: se detiene al llegar a 3 PR esperando a Emilio'
Assert-Igual 3 @($w.Filas | Where-Object { $_.Estado -ceq 'en PR' }).Count '3: quedan tres en PR'
Assert-Igual 0 @($w.Filas | Where-Object { $_.Estado -ceq 'hecha' }).Count '3: ninguna se une sola'
$w.Filas | Where-Object { $_.Id -ceq 'u1' } | ForEach-Object { $_.Estado = 'hecha' }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 10 }) (New-Pasos $w)
Assert-Igual 4 $w.Ejecutadas.Count '3: al unir Emilio un PR, el ciclo toma otra tarea'

# 4. Tres fallos seguidos: parada, y la parada guardada impide arrancar de nuevo.
$w = New-Mundo @(1..5 | ForEach-Object { New-FichaPrueba "f$_" 'ninguna'; New-Fila "f$_" 'pendiente' }) @{ ResultadoPorDefecto = 'fallo' }
$p4 = New-Parametros
$r = Invoke-CicloContinuo $p4 (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '4: se detiene a la tercera'
Assert-Igual 2 $r.Codigo '4: codigo 2'
Assert-Igual 1 (Get-Avisos $w 'parada').Count '4: aviso de parada'
New-FichaPrueba 'g1' 'ninguna'
$w2 = New-Mundo @(New-Fila 'g1' 'pendiente')
$r = Invoke-CicloContinuo $p4 (New-Pasos $w2)
Assert-Igual 0 $w2.Ejecutadas.Count '4: con una parada guardada no se toma nada'
Assert-Igual 2 $r.Codigo '4: y el codigo sigue siendo 2'

# 5. Un exito reinicia los fallos seguidos.
foreach ($n in 'h1', 'h2', 'h3', 'h4', 'h5') { New-FichaPrueba $n 'ninguna' }
$w = New-Mundo @('h1', 'h2', 'h3', 'h4', 'h5' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ Resultados = @{ h1 = 'fallo'; h2 = 'bloquea'; h4 = 'fallo'; h5 = 'fallo' } }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 5 $w.Ejecutadas.Count '5: h3 (PR) reinicia la cuenta, asi que h4 y h5 no completan 3 seguidos'
Assert-Igual 0 $r.Codigo '5: sin parada'

# 5b. Resultados de tiempo agotado seguidos cuentan como fallos y paran el ciclo.
foreach ($n in 'm1', 'm2', 'm3', 'm4') { New-FichaPrueba $n 'ninguna' }
$w = New-Mundo @('m1', 'm2', 'm3', 'm4' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ ResultadoPorDefecto = 'tiempo' }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '5b: tres tiempos agotados seguidos detienen el ciclo'
Assert-Igual 2 $r.Codigo '5b: codigo 2'

# 6. Tarea rechazada o con secreto: parada a la primera.
New-FichaPrueba 'r1' 'ninguna'; New-FichaPrueba 'r2' 'ninguna'
$w = New-Mundo @((New-Fila 'r1' 'pendiente'), (New-Fila 'r2' 'pendiente')) @{ Resultados = @{ r1 = 'parada' } }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 1 $w.Ejecutadas.Count '6: a la primera parada no toma otra'
Assert-Igual 2 $r.Codigo '6: codigo 2'

# 7. Limite de uso de Codex: espera sin tomar nada y se reanuda con las siguientes.
foreach ($n in 'l1', 'l2', 'l3') { New-FichaPrueba $n 'ninguna' }
$w = New-Mundo @('l1', 'l2', 'l3' | ForEach-Object { New-Fila $_ 'pendiente' }) @{ Resultados = @{ l1 = 'limite' } }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 600 }) (New-Pasos $w)
Assert-Igual 'l1,l2,l3' ($w.Ejecutadas -join ',') '7: tras el limite se reanuda con las siguientes'
Assert-Igual 'True' (@(Get-Avisos $w 'alerta' | Where-Object { $_ -match 'codex' }).Count -ge 1) '7: avisa el limite de codex'
Assert-Igual 'True' ($w.Dormidas -ge 1) '7: durmio mientras esperaba el cupo'

# 8. Limite de Claude: Codex sigue produciendo hasta el tope sin revisar y espera.
$w = New-Mundo @(1..6 | ForEach-Object { New-FichaPrueba "c$_" 'ninguna'; New-Fila "c$_" 'pendiente' }) @{ ClaudeHasta = $ahora0.AddMinutes(40) }
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 25 }) (New-Pasos $w)
Assert-Igual 3 $w.Ejecutadas.Count '8: con Claude agotado, Codex produce 3 tareas sin revisar y espera'

# 9. PARAR y desactivar.
$w = New-Mundo @((New-Fila 'd1' 'pendiente')) @{ Parar = $true }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '9: con PARAR no toma nada'
$w = New-Mundo @((New-Fila 'd1' 'pendiente')) @{ Activo = $false }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '9: sin la bandera de activo no toma nada'

# 10. Reinicio: lo que quedo en curso sin ciclo vivo se para y se avisa; no se reintenta.
$w = New-Mundo @((New-Fila 'o1' 'en curso'), (New-Fila 'd1' 'pendiente')) @{ Parar = $true }
$r = Invoke-CicloContinuo (New-Parametros) (New-Pasos $w)
Assert-Igual 'parada' (@($w.Filas | Where-Object { $_.Id -ceq 'o1' }))[0].Estado '10: la fila huerfana queda parada'
Assert-Igual 1 @(Get-Avisos $w 'alerta' | Where-Object { $_ -match 'o1' }).Count '10: se avisa'

# 10b. Un latido escrito por este mismo proceso no cuenta como ciclo vivo: la fila huerfana se para igual.
$w = New-Mundo @((New-Fila 'o2' 'en curso')) @{ Parar = $true }
$p = New-Pasos $w
$p.LeerLatido = { [pscustomobject]@{ Pid = 4242; Hora = $ahora0.ToString('s'); Tarea = ''; Paso = 'inicio' } }.GetNewClosure()
$p.ProcesoVivo = { param($x) $true }
$r = Invoke-CicloContinuo (New-Parametros) $p
Assert-Igual 'parada' $w.Filas[0].Estado '10b: con el latido propio, la fila huerfana se para'
$w = New-Mundo @((New-Fila 'o3' 'en curso')) @{ Parar = $true }
$p = New-Pasos $w
$p.LeerLatido = { [pscustomobject]@{ Pid = 7777; Hora = $ahora0.ToString('s'); Tarea = ''; Paso = 'espera' } }.GetNewClosure()
$p.ProcesoVivo = { param($x) $true }
$r = Invoke-CicloContinuo (New-Parametros) $p
Assert-Igual 'en curso' $w.Filas[0].Estado '10b: con el latido de otro ciclo vivo y reciente, no se toca'

# 11. Una revision que quedo a medias por un limite de Claude se retoma cuando Claude vuelve, sin repetir la tarea.
$w = New-Mundo @((New-Fila 'v1' 'pendiente'))
$w.Filas[0].Estado = $listaRev
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 0 $w.Ejecutadas.Count '11: no vuelve a ejecutar Codex'
Assert-Igual 'v1' ($w.Retomadas -join ',') '11: la retoma una sola vez'
Assert-Igual 'en PR' $w.Filas[0].Estado '11: y queda en PR, sin unir'

# 12. Un bloque con todos sus PR abiertos se anuncia una sola vez.
New-FichaPrueba 'b1' 'ninguna'; New-FichaPrueba 'b2' 'ninguna'
$w = New-Mundo @((New-Fila 'b1' 'pendiente'), (New-Fila 'b2' 'pendiente'))
$r = Invoke-CicloContinuo (New-Parametros @{ MaxMinutos = 60 }) (New-Pasos $w)
Assert-Igual 1 @(Get-Avisos $w 'info' | Where-Object { $_ -match 'Bloque B01' }).Count '12: el bloque se anuncia una vez'

Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue
if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DEL CICLO: OK'; exit 0 }
Write-Output "PRUEBAS DEL CICLO: $($script:fallos) fallo(s)"
exit 1
