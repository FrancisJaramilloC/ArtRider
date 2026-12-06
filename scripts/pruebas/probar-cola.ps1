# Pruebas de la cola. Trabaja solo sobre copias en la carpeta temporal.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-cola.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'lib\cola-funciones.ps1')

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}
function Assert-Lanza([scriptblock]$Accion, [string]$Caso) {
    $lanzo = $false
    try { & $Accion | Out-Null } catch { $lanzo = $true }
    if (-not $lanzo) { $script:fallos++; Write-Output "FALLO: $Caso (no lanzo error)" }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ("cola-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $temporal | Out-Null
$cola = Join-Path $temporal 'COLA.md'
$parar = Join-Path $temporal 'PARAR'
$utf8 = New-Object Text.UTF8Encoding $false
$o = [char]0x00F3
$cabecera = @('# Cola', '', "| id | tarea | due$([char]0x00F1)o | delicado | estado | rama | notas |", '| --- | --- | --- | --- | --- | --- | --- |')
function Set-Cola([string[]]$Filas) { [IO.File]::WriteAllText($cola, (($cabecera + $Filas + @('', 'pie')) -join "`n") + "`n", $utf8) }

$filas = @(
    '| a | docs/tareas/a.md | claude | no | pendiente | fix/a | |',
    '| b | docs/tareas/b.md | codex | si | pendiente | fix/b | |',
    '| c | docs/tareas/c.md | codex | quizas | pendiente | fix/c | |',
    '| d | docs/tareas/d.md | codex | no | hecha | fix/d | |',
    '| e | docs/tareas/e.md | codex | no | pendiente | fix/e | nota |',
    '| f | docs/tareas/f.md | codex | no | pendiente | fix/f | |'
)
Set-Cola $filas

# Lectura
$tareas = @(Get-Cola -Ruta $cola)
Assert-Igual 6 $tareas.Count 'lee todas las filas'
Assert-Igual 'nota' $tareas[4].Notas 'lee las notas'

# Eleccion: primera pendiente, del dueno, con delicado exactamente "no"
Assert-Igual 'e' (Get-SiguienteTarea -Ruta $cola -Dueno codex).Id 'salta delicadas, dudosas y hechas'
Assert-Igual 'a' (Get-SiguienteTarea -Ruta $cola -Dueno claude).Id 'separa por dueno'
Assert-Igual 'f' (Get-SiguienteTarea -Ruta $cola -Dueno codex -Excluir 'e').Id 'respeta exclusiones'

# Tomar marca en curso y no repite
$antes = [IO.File]::ReadAllText($cola)
Assert-Igual 'e' (Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar).Id 'toma la primera'
Assert-Igual 'f' (Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar).Id 'no repite la tomada'
Assert-Igual '' (Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar).Id 'sin pendientes devuelve nada'
Assert-Igual 'en curso' @(Get-Cola -Ruta $cola)[4].Estado 'queda en curso'
$despues = [IO.File]::ReadAllText($cola)
Assert-Igual ($antes -split "`n").Count ($despues -split "`n").Count 'no agrega ni quita lineas'
Assert-Igual $true ($despues.Contains('pie')) 'conserva el texto ajeno'

# Actualizar
$revision = "lista para revisi${o}n"
Set-TareaCola -Ruta $cola -Id e -Estado $revision -Notas "con | barra`ny salto"
$e = @(Get-Cola -Ruta $cola)[4]
Assert-Igual $revision $e.Estado 'guarda estado con tilde'
Assert-Igual 'con / barra y salto' $e.Notas 'limpia barras y saltos'
Assert-Igual 'fix/e' $e.Rama 'conserva la rama'
Assert-Lanza { Set-TareaCola -Ruta $cola -Id e -Estado 'inventado' } 'rechaza estado desconocido'
Assert-Lanza { Set-TareaCola -Ruta $cola -Id zz -Estado 'hecha' } 'rechaza id inexistente'

# Interruptor de parada
Set-Cola $filas
[IO.File]::WriteAllText($parar, '', $utf8)
Assert-Igual '' (Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar).Id 'con PARAR no toma'
[IO.File]::Delete($parar)

# Filas invalidas
Set-Cola @('| a | docs/tareas/a.md | codex | no | pendiente | fix/a |')
Assert-Lanza { Get-Cola -Ruta $cola } 'rechaza fila con columnas de menos'
Set-Cola @('| a | ../fuera.md | codex | no | pendiente | fix/a | |')
Assert-Lanza { Get-Cola -Ruta $cola } 'rechaza ficha fuera de docs/tareas'
Set-Cola @('| a | docs/tareas/a.md | codex | no | pendiente | develop | |')
Assert-Lanza { Get-Cola -Ruta $cola } 'rechaza rama no permitida'
Set-Cola @($filas[0], $filas[0])
Assert-Lanza { Get-Cola -Ruta $cola } 'rechaza id duplicado'

# Candado de archivo: ocupado, agota la espera
Set-Cola $filas
$ajeno = [IO.File]::Open("$cola.lock", 'OpenOrCreate', 'ReadWrite', 'None')
Assert-Lanza { Invoke-TomarTarea -Ruta $cola -Dueno codex -RutaParar $parar -EsperaSeg 1 } 'respeta el candado ajeno'
$ajeno.Dispose()

# Concurrencia: dos procesos no toman la misma tarea
Set-Cola @(1..30 | ForEach-Object { "| t$_ | docs/tareas/t$_.md | codex | no | pendiente | fix/t$_ | |" })
$obrero = Join-Path $temporal 'obrero.ps1'
[IO.File]::WriteAllText($obrero, @'
param($Lib, $Cola, $Parar, $Salida)
. $Lib
while ($true) {
    $t = Invoke-TomarTarea -Ruta $Cola -Dueno codex -RutaParar $Parar -EsperaSeg 60
    if (-not $t) { break }
    Add-Content -LiteralPath $Salida -Value $t.Id
}
'@, $utf8)
$motor = (Get-Process -Id $PID).Path
$lib = Join-Path $Scripts 'lib\cola-funciones.ps1'
$procesos = 1..2 | ForEach-Object {
    Start-Process -FilePath $motor -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$obrero`"", "`"$lib`"", "`"$cola`"", "`"$parar`"", "`"$temporal\salida$_.txt`"")
}
$procesos | ForEach-Object { $_.WaitForExit(120000) | Out-Null }
$tomadas = @(1..2 | ForEach-Object { if (Test-Path "$temporal\salida$_.txt") { Get-Content "$temporal\salida$_.txt" } })
Assert-Igual 30 $tomadas.Count 'se toman las 30 una vez'
Assert-Igual 30 @($tomadas | Sort-Object -Unique).Count 'ninguna repetida'

# Candado de instancia unica
$uno = Enter-CandadoInstancia -Nombre "prueba-$PID"
Assert-Igual $true ($null -ne $uno) 'toma el candado de instancia'
$hijo = Join-Path $temporal 'instancia.ps1'
[IO.File]::WriteAllText($hijo, 'param($Lib, $Nombre) . $Lib; if (Enter-CandadoInstancia -Nombre $Nombre) { exit 0 } else { exit 3 }', $utf8)
& $motor -NoProfile -ExecutionPolicy Bypass -File $hijo $lib "prueba-$PID"
Assert-Igual 3 $LASTEXITCODE 'otro proceso no lo toma'
Exit-CandadoInstancia $uno
& $motor -NoProfile -ExecutionPolicy Bypass -File $hijo $lib "prueba-$PID"
Assert-Igual 0 $LASTEXITCODE 'se libera'

# CLI en simulacion: no escribe nada
Set-Cola $filas
$antes = [IO.File]::ReadAllText($cola)
$archivos = @(Get-ChildItem -LiteralPath $temporal).Count
& $motor -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts 'cola.ps1') -Accion tomar -Dueno codex -Ruta $cola -Simular | Out-Null
Assert-Igual 0 $LASTEXITCODE 'cli simular sale bien'
Assert-Igual $antes ([IO.File]::ReadAllText($cola)) 'cli simular no escribe'
Assert-Igual $archivos @(Get-ChildItem -LiteralPath $temporal).Count 'cli simular no crea archivos'

# Otro proceso abre la cola sin compartirla unos 500 ms: el reemplazo reintenta y termina bien.
Set-Cola @('| e | docs/tareas/e.md | codex | no | pendiente | fix/e | |')
$motor = (Get-Process -Id $PID).Path
$env:COLA_PRUEBA_RUTA = $cola
$ocupa = Start-Process -FilePath $motor -ArgumentList @('-NoProfile', '-Command', '$f = [IO.File]::Open($env:COLA_PRUEBA_RUTA, ''Open'', ''Read'', ''None''); Start-Sleep -Milliseconds 700; $f.Dispose()') -PassThru -WindowStyle Hidden
Remove-Item Env:COLA_PRUEBA_RUTA
$bloqueada = $false
for ($i = 0; $i -lt 300 -and -not $bloqueada; $i++) { try { $p = [IO.File]::Open($cola, 'Open', 'Read', 'ReadWrite'); $p.Dispose(); Start-Sleep -Milliseconds 20 } catch { $bloqueada = $true } }
Assert-Igual $true $bloqueada 'la prueba llego a ver la cola bloqueada por el otro proceso'
Set-TareaCola -Ruta $cola -Id e -Estado 'en curso' -Notas 'con el archivo ocupado'
$ocupa.WaitForExit()
Assert-Igual 'en curso' (@(Get-Cola -Ruta $cola | Where-Object { $_.Id -eq 'e' })[0].Estado) 'el reemplazo reintenta si la cola esta ocupada un instante'

Get-ChildItem -LiteralPath $temporal -File | ForEach-Object { [IO.File]::Delete($_.FullName) }
[IO.Directory]::Delete($temporal)
if ($script:fallos) { Write-Output "FALLOS: $($script:fallos)"; exit 1 }
Write-Output "OK (PowerShell $($PSVersionTable.PSVersion))"
exit 0
