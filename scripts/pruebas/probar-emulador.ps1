# Pruebas de las funciones del emulador y de probar-emulador.ps1 -Simular. No arrancan ningun emulador.
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\pruebas\probar-emulador.ps1   (y lo mismo con pwsh)
$ErrorActionPreference = 'Stop'
$DirectorioScript = Split-Path -Parent $MyInvocation.MyCommand.Path
$Scripts = Split-Path -Parent $DirectorioScript
. (Join-Path $Scripts 'ciclo\emulador-funciones.ps1')

$script:fallos = 0
function Assert-Igual($Esperado, $Real, [string]$Caso) {
    if ("$Esperado" -cne "$Real") { $script:fallos++; Write-Output "FALLO: $Caso (esperado '$Esperado', real '$Real')" }
}

# RAM: el piso es un limite real.
Assert-Igual 'True' (Test-RamSuficiente 3000 3000) 'justo en el piso'
Assert-Igual 'False' (Test-RamSuficiente 2999 3000) 'bajo el piso'

# Argumentos: acotados y sin ventana.
$a = (Get-ArgumentosEmulador 'X' 2 1536) -join ' '
Assert-Igual 'True' ($a -match '-no-window' -and $a -match '-memory 1536' -and $a -match '-cores 2' -and $a -match '-avd X') 'argumentos acotados'

# Volcado de la interfaz.
$xml = '<node text="Continuar con correo" content-desc="" /><node text="" content-desc="Atras" />'
Assert-Igual 'True' (Test-TextoEnVolcadoUi $xml 'Continuar con correo') 'texto en atributo text'
Assert-Igual 'True' (Test-TextoEnVolcadoUi $xml 'Atras') 'texto en content-desc'
Assert-Igual 'False' (Test-TextoEnVolcadoUi $xml 'Otro') 'texto ausente'
Assert-Igual 'False' (Test-TextoEnVolcadoUi '' 'x') 'volcado vacio'
Assert-Igual 'True' (Test-TextoEnVolcadoUi '<n text="a.b (c)"/>' 'a.b (c)') 'caracteres de regex escapados'

# Modo: emulador, alterno o ninguno.
$m = Select-ModoPrueba 'auto' @() $true 6000 3000 $false $true
Assert-Igual 'emulador' $m.Modo 'todo listo: emulador'
$m = Select-ModoPrueba 'auto' @() $true 2000 3000 $false $true
Assert-Igual 'web' $m.Modo 'poca RAM con alterno: web'
Assert-Igual 'True' ($m.Motivo -match 'poca RAM') 'el motivo dice poca RAM'
$m = Select-ModoPrueba 'auto' @() $true 2000 3000 $false $false
Assert-Igual 'ninguno' $m.Modo 'poca RAM sin alterno: ninguno'
$m = Select-ModoPrueba 'auto' @('adb') $true 9000 3000 $false $true
Assert-Igual 'web' $m.Modo 'falta adb: web'
$m = Select-ModoPrueba 'auto' @() $false 9000 3000 $false $true
Assert-Igual 'web' $m.Modo 'sin aceleracion: web'
$m = Select-ModoPrueba 'auto' @() $true 9000 3000 $true $true
Assert-Igual 'ninguno' $m.Modo 'pausado nunca cae al alterno'
$m = Select-ModoPrueba 'emulador' @() $true 2000 3000 $false $true
Assert-Igual 'ninguno' $m.Modo 'pidio emulador y no se puede: ninguno'
$m = Select-ModoPrueba 'web' @('adb') $false 0 3000 $true $false
Assert-Igual 'web' $m.Modo 'pidio web: web'

# SDK inexistente: lo dice.
Assert-Igual 'False' ((Get-FaltantesEmulador '' 'X').Count -eq 0) 'sin SDK falta algo'

# El script en simulacion no arranca nada y sale con 0. Se usa una raiz temporal limpia: no depende de la bandera real ni de la RAM del equipo.
$raiz = Join-Path ([IO.Path]::GetTempPath()) ('emu-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $raiz | Out-Null
$script = Join-Path $Scripts 'probar-emulador.ps1'
try {
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Simular -Raiz $raiz -RamMinimaLibreMB 16384 -MemoriaMB 3072 -SinAvisar 2>&1 | Out-String
    Assert-Igual 0 $LASTEXITCODE 'simulacion sale con 0'
    Assert-Igual 'True' ($salida -match 'SIMULACION' -and $salida -match 'Modo elegido: (web|ninguno|emulador)') 'la simulacion informa el modo'
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Simular -Raiz $raiz -RamMinimaLibreMB 16384 -SinAlterno -SinAvisar 2>&1 | Out-String
    Assert-Igual 'False' ($salida -match 'Modo elegido: web') 'sin alterno, nunca web'

    # -Pausar con -Simular no escribe nada.
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Pausar -Simular -Raiz $raiz 2>&1
    Assert-Igual 3 $LASTEXITCODE 'pausar simulado sale con 3'
    Assert-Igual 'False' (Test-PausaEmulador $raiz) 'pausar simulado no crea la bandera'

    # Con la bandera puesta, ni emulador ni alterno: la simulacion lo dice.
    New-Item -ItemType Directory -Force (Join-Path $raiz 'docs\informes-locales') | Out-Null
    [IO.File]::WriteAllText((Get-RutaPausaEmulador $raiz), 'x')
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Simular -Raiz $raiz -SinAvisar 2>&1 | Out-String
    Assert-Igual 'True' ($salida -match 'Modo elegido: ninguno' -and $salida -match 'pausa: True') 'con la bandera: ninguno por pausa'
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Reanudar -Raiz $raiz 2>&1
    Assert-Igual 'False' (Test-PausaEmulador $raiz) 'reanudar borra la bandera'
} finally { Remove-Item -LiteralPath $raiz -Recurse -Force -ErrorAction SilentlyContinue }

if ($script:fallos -eq 0) { Write-Output 'PRUEBAS DEL EMULADOR: OK'; exit 0 }
Write-Output "PRUEBAS DEL EMULADOR: $($script:fallos) fallo(s)"
exit 1
