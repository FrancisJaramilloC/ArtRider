# Pruebas de la accion "agregar" de la cola. Trabaja solo sobre copias en la carpeta temporal.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-cola-agregar.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'lib\cola-funciones.ps1')
$ScriptCola = Join-Path $Scripts 'cola.ps1'

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}
function Invoke-Cola([string[]]$Argumentos) {
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File $ScriptCola @Argumentos 2>&1 | Out-String
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}

$temporal = Join-Path ([IO.Path]::GetTempPath()) ('cola-agregar-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $temporal | Out-Null
$cola = Join-Path $temporal 'COLA.md'
$utf8 = New-Object Text.UTF8Encoding $false
$cabecera = "# Cola`r`n`r`n| id | tarea | due$([char]0x00F1)o | delicado | estado | rama | notas |`r`n| --- | --- | --- | --- | --- | --- | --- |`r`n"
try {
    # Cola con una fila y pie, saltos de linea de Windows.
    [IO.File]::WriteAllText($cola, $cabecera + "| a | docs/tareas/a.md | codex | no | hecha | chore/a | x |`r`n`r`npie`r`n", $utf8)
    $base = @('-Accion', 'agregar', '-Ruta', $cola)

    $r = Invoke-Cola ($base + @('-Id', 'b', '-Ficha', 'docs/tareas/b.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/b', '-Notas', 'bloque B01'))
    Assert-Igual 0 $r.Codigo 'agrega una fila'
    $filas = @(Get-Cola -Ruta $cola)
    Assert-Igual 2 $filas.Count 'quedan dos filas'
    Assert-Igual 'pendiente' $filas[1].Estado 'estado por defecto pendiente'
    Assert-Igual 'bloque B01' $filas[1].Notas 'guarda las notas'
    $texto = [IO.File]::ReadAllText($cola)
    Assert-Igual 'True' ($texto.EndsWith("pie`r`n")) 'el pie queda igual'
    Assert-Igual 'True' ($texto.IndexOf('| b |') -lt $texto.IndexOf('pie')) 'la fila nueva va antes del pie'
    Assert-Igual 'False' ($texto -match "[^\r]\n") 'los saltos de linea siguen siendo de Windows'

    $r = Invoke-Cola ($base + @('-Id', 'b', '-Ficha', 'docs/tareas/b.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/b2'))
    Assert-Igual 1 $r.Codigo 'rechaza un id repetido'
    $r = Invoke-Cola ($base + @('-Id', 'c', '-Ficha', 'docs/tareas/c.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'main'))
    Assert-Igual 1 $r.Codigo 'rechaza una rama no permitida'
    $r = Invoke-Cola ($base + @('-Id', 'c', '-Ficha', 'otra/c.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/c'))
    Assert-Igual 1 $r.Codigo 'rechaza una ficha fuera de docs/tareas'
    $r = Invoke-Cola ($base + @('-Id', 'c', '-Ficha', 'docs/tareas/c.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/c', '-Estado', 'inventado'))
    Assert-Igual 1 $r.Codigo 'rechaza un estado desconocido'
    $r = Invoke-Cola ($base + @('-Id', 'c', '-Ficha', 'docs/tareas/c.md', '-Dueno', 'codex', '-Rama', 'chore/c'))
    Assert-Igual 1 $r.Codigo 'rechaza si falta delicado'
    $r = Invoke-Cola ($base + @('-Id', 'c', '-Ficha', 'docs/tareas/c.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/c', '-Notas', 'a | b'))
    Assert-Igual 0 $r.Codigo 'un | en las notas se convierte en /'
    Assert-Igual 'a / b' (@(Get-Cola -Ruta $cola)[2].Notas) 'notas sin barra vertical'
    Assert-Igual 3 (@(Get-Cola -Ruta $cola)).Count 'solo entraron las filas validas'

    # -Simular no escribe.
    $antes = [IO.File]::ReadAllText($cola)
    $r = Invoke-Cola ($base + @('-Id', 'd', '-Ficha', 'docs/tareas/d.md', '-Dueno', 'codex', '-Delicado', 'no', '-Rama', 'chore/d', '-Simular'))
    Assert-Igual 0 $r.Codigo 'simulacion sale con 0'
    Assert-Igual $antes ([IO.File]::ReadAllText($cola)) 'simulacion no escribe'

    # Un salto de linea o una barra vertical en un campo no cuela filas extra (llamada directa a la funcion).
    $lanzo = $false
    try { Add-TareaCola -Ruta $cola -Id "zz`n" -Tarea 'docs/tareas/zz.md' -Dueno codex -Delicado no -Rama 'chore/zz' } catch { $lanzo = $true }
    Assert-Igual 'True' $lanzo 'rechaza un id con salto de linea'
    $lanzo = $false
    try { Add-TareaCola -Ruta $cola -Id 'zy' -Tarea 'docs/tareas/zy.md|x' -Dueno codex -Delicado no -Rama 'chore/zy' } catch { $lanzo = $true }
    Assert-Igual 'True' $lanzo 'rechaza una barra vertical en la ficha'

    # Cola sin filas: la fila entra bajo la cabecera.
    [IO.File]::WriteAllText($cola, $cabecera + "`r`npie`r`n", $utf8)
    $r = Invoke-Cola ($base + @('-Id', 'e', '-Ficha', 'docs/tareas/e.md', '-Dueno', 'claude', '-Delicado', 'no', '-Rama', 'fix/e'))
    Assert-Igual 0 $r.Codigo 'agrega en una cola sin filas'
    Assert-Igual 1 (@(Get-Cola -Ruta $cola)).Count 'la fila quedo en la tabla vacia'

    # Carrera: seis procesos agregan a la vez; ninguna fila se pierde.
    [IO.File]::WriteAllText($cola, $cabecera + "`r`npie`r`n", $utf8)
    $procesos = 1..6 | ForEach-Object {
        $n = $_
        Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptCola,
            '-Accion', 'agregar', '-Ruta', $cola, '-Id', "t$n", '-Ficha', "docs/tareas/t$n.md", '-Dueno', 'codex', '-Delicado', 'no', '-Rama', "chore/t$n")
    }
    $procesos | Wait-Process -Timeout 120
    Assert-Igual 6 (@(Get-Cola -Ruta $cola)).Count 'la carrera de 6 procesos no pierde filas'
} finally { Remove-Item -LiteralPath $temporal -Recurse -Force -ErrorAction SilentlyContinue }

if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DE COLA AGREGAR: OK'; exit 0 }
Write-Output "PRUEBAS DE COLA AGREGAR: $($script:fallos) fallo(s)"
exit 1
