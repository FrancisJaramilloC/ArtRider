# Pruebas de activar-ciclo.ps1 y desactivar-ciclo.ps1 en una carpeta temporal. Usan nombres de tarea que no existen y -SinTarea,
# asi que nunca tocan el Programador de tareas real ni la bandera real.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-activacion.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}
function Invoke-Script([string]$Nombre, [string[]]$Argumentos) {
    $ErrorActionPreference = 'Continue'
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Scripts $Nombre) @Argumentos 2>&1 | Out-String
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}

$raiz = Join-Path ([IO.Path]::GetTempPath()) ('activ-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $raiz 'docs\informes-locales'), (Join-Path $raiz 'scripts') | Out-Null
[IO.File]::WriteAllText((Join-Path $raiz 'docs\COLA.md'), '| id |', (New-Object Text.UTF8Encoding $false))
[IO.File]::WriteAllText((Join-Path $raiz 'scripts\ciclo-continuo.ps1'), '# prueba', (New-Object Text.UTF8Encoding $false))
$bandera = Join-Path $raiz 'docs\informes-locales\CICLO-ACTIVO'
$estado = Join-Path $raiz 'docs\informes-locales\ciclo-estado.json'
$falsa = @('-NombreTarea', 'ArtRider-prueba-inexistente', '-NombreBucle', 'ArtRider-bucle-inexistente', '-Raiz', $raiz)

# Simulacion: no cambia nada.
$r = Invoke-Script 'activar-ciclo.ps1' (@('-Simular') + $falsa)
Assert-Igual 0 $r.Codigo 'activar -Simular: sale con 0'
Assert-Igual 'False' (Test-Path -LiteralPath $bandera) 'activar -Simular: no crea la bandera'
Assert-Igual 'True' ($r.Salida -match 'SIMULACION') 'activar -Simular: lo dice'

# Falta la cola o el script: no se activa.
$r = Invoke-Script 'activar-ciclo.ps1' @('-SinTarea', '-Raiz', (Join-Path $raiz 'no-existe'))
Assert-Igual 1 $r.Codigo 'activar sin cola ni script: falla'

# Hora invalida: la validacion de parametros lo rechaza.
$r = Invoke-Script 'activar-ciclo.ps1' (@('-SinTarea', '-Hora', '25:99') + $falsa)
Assert-Igual 'True' ($r.Codigo -ne 0) 'activar con hora invalida: falla'
Assert-Igual 'False' (Test-Path -LiteralPath $bandera) 'activar con hora invalida: no crea la bandera'

# Solo bandera.
$r = Invoke-Script 'activar-ciclo.ps1' (@('-SinTarea') + $falsa)
Assert-Igual 0 $r.Codigo 'activar -SinTarea: sale con 0'
Assert-Igual 'True' (Test-Path -LiteralPath $bandera) 'activar -SinTarea: crea la bandera'

# Desactivar en simulacion no borra; sin simulacion borra.
$r = Invoke-Script 'desactivar-ciclo.ps1' (@('-Simular') + $falsa)
Assert-Igual 'True' (Test-Path -LiteralPath $bandera) 'desactivar -Simular: la bandera sigue'
$r = Invoke-Script 'desactivar-ciclo.ps1' $falsa
Assert-Igual 0 $r.Codigo 'desactivar: sale con 0'
Assert-Igual 'False' (Test-Path -LiteralPath $bandera) 'desactivar: borra la bandera'

# Levantar la parada: limpia el estado y docs\PARAR, y deja el resto.
[IO.File]::WriteAllText($estado, '{"Version":1,"Parada":"3 fallos seguidos","FallosSeguidos":3,"BloquesAnunciados":["B01"]}', (New-Object Text.UTF8Encoding $false))
[IO.File]::WriteAllText((Join-Path $raiz 'docs\PARAR'), '', (New-Object Text.UTF8Encoding $false))
$r = Invoke-Script 'desactivar-ciclo.ps1' (@('-LevantarParada') + $falsa)
$datos = [IO.File]::ReadAllText($estado) | ConvertFrom-Json
Assert-Igual '|0|B01' "$($datos.Parada)|$($datos.FallosSeguidos)|$(@($datos.BloquesAnunciados) -join ',')" 'levantar parada: limpia solo la parada'
Assert-Igual 'False' (Test-Path -LiteralPath (Join-Path $raiz 'docs\PARAR')) 'levantar parada: borra docs\PARAR'
[IO.File]::WriteAllText($estado, '{ no es json', (New-Object Text.UTF8Encoding $false))
$r = Invoke-Script 'desactivar-ciclo.ps1' (@('-LevantarParada') + $falsa)
Assert-Igual 1 $r.Codigo 'levantar parada con estado ilegible: falla sin adivinar'

# Los scripts son ASCII (PowerShell 5.1 lee mal el UTF-8 sin BOM).
foreach ($n in 'activar-ciclo.ps1', 'desactivar-ciclo.ps1') {
    $bytes = [IO.File]::ReadAllBytes((Join-Path $Scripts $n))
    Assert-Igual 0 @($bytes | Where-Object { $_ -gt 127 }).Count "$n es ASCII"
}

Remove-Item -LiteralPath $raiz -Recurse -Force -ErrorAction SilentlyContinue
if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DE ACTIVACION: OK'; exit 0 }
Write-Output "PRUEBAS DE ACTIVACION: $($script:fallos) fallo(s)"
exit 1
