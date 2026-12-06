# Funciones del emulador de Android. Solo definiciones; codigo en ASCII (Windows PowerShell 5.1 lee mal las tildes sin BOM).
# Las usa scripts\probar-emulador.ps1 y sus pruebas (scripts\pruebas\probar-emulador.ps1).

# Carpeta del SDK de Android: variable ANDROID_HOME o ANDROID_SDK_ROOT, o la ruta por defecto de Android Studio.
function Get-SdkAndroid([string]$Candidata = '') {
    $opciones = @($Candidata, $env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) | Where-Object { $_ }
    foreach ($ruta in $opciones) { if (Test-Path -LiteralPath (Join-Path $ruta 'platform-tools')) { return $ruta } }
    return ''
}

# Que le falta al equipo para usar el emulador. Lista vacia = nada falta.
function Get-FaltantesEmulador([string]$Sdk, [string]$Avd) {
    $falta = @()
    if (-not $Sdk) { return @('SDK de Android (Android Studio o herramientas de linea de comandos)') }
    if (-not (Test-Path -LiteralPath (Join-Path $Sdk 'platform-tools\adb.exe'))) { $falta += 'adb (platform-tools)' }
    if (-not (Test-Path -LiteralPath (Join-Path $Sdk 'emulator\emulator.exe'))) { $falta += 'emulator' }
    $carpetaAvd = if ($env:ANDROID_AVD_HOME) { $env:ANDROID_AVD_HOME }
        elseif ($env:ANDROID_USER_HOME) { Join-Path $env:ANDROID_USER_HOME 'avd' }
        else { Join-Path $env:USERPROFILE '.android\avd' }
    if (-not (Test-Path -LiteralPath (Join-Path $carpetaAvd "$Avd.ini"))) { $falta += "AVD '$Avd'" }
    return $falta
}

function Get-RamLibreMB {
    $os = Get-CimInstance Win32_OperatingSystem
    return [int][Math]::Floor($os.FreePhysicalMemory / 1024)
}

# El emulador necesita su memoria mas el sistema; por debajo del piso no se arranca para no ahogar el equipo de desarrollo.
function Test-RamSuficiente([int]$LibreMB, [int]$MinimoMB) { return ($LibreMB -ge $MinimoMB) }

# Argumentos del emulador: sin ventana ni audio, memoria y nucleos acotados.
function Get-ArgumentosEmulador([string]$Avd, [int]$Nucleos, [int]$MemoriaMB, [int]$Puerto = 5554) {
    return @('-avd', $Avd, '-port', "$Puerto", '-no-window', '-no-audio', '-no-boot-anim', '-no-snapshot-save',
        '-memory', "$MemoriaMB", '-cores', "$Nucleos", '-gpu', 'swiftshader_indirect')
}

# El volcado de uiautomator (XML) contiene el texto buscado en algun atributo text o content-desc.
function Test-TextoEnVolcadoUi([string]$Xml, [string]$Texto) {
    if (-not $Xml -or -not $Texto) { return $false }
    $buscado = [Regex]::Escape($Texto)
    return [bool]($Xml -match "(text|content-desc)=`"[^`"]*$buscado[^`"]*`"")
}

# La aceleracion por hardware (WHPX o similar) la informa el propio emulador.
function Test-AceleracionEmulador([string]$Sdk) {
    $exe = Join-Path $Sdk 'emulator\emulator.exe'
    if (-not (Test-Path -LiteralPath $exe)) { return $false }
    $texto = (& $exe -accel-check 2>&1 | Out-String)
    return [bool]($texto -match '(?im)^\s*(WHPX|HAXM|KVM|Hyper-V)\b.*\bis installed and usable')
}

# Interruptor local para pausar el emulador sin tocar el resto: mientras exista, no arranca.
function Get-RutaPausaEmulador([string]$Repo) { Join-Path $Repo 'docs\informes-locales\PAUSAR-EMULADOR' }
function Test-PausaEmulador([string]$Repo) { Test-Path -LiteralPath (Get-RutaPausaEmulador $Repo) }

# Decide el modo: emulador si se puede; si no, el plan alterno (Playwright con Expo web) cuando esta permitido.
# Devuelve @{ Modo = 'emulador'|'web'|'ninguno'; Motivo = texto }.
function Select-ModoPrueba([string]$Pedido, [string[]]$Faltantes, [bool]$Acelerado, [int]$RamLibreMB, [int]$RamMinimaMB, [bool]$Pausado, [bool]$PermitirAlterno) {
    if ($Pedido -eq 'web') { return @{ Modo = 'web'; Motivo = 'pedido' } }
    $motivo = ''
    if ($Pausado) { $motivo = 'emulador pausado (existe PAUSAR-EMULADOR)' }
    elseif (@($Faltantes).Count) { $motivo = 'falta: ' + (@($Faltantes) -join ', ') }
    elseif (-not $Acelerado) { $motivo = 'sin aceleracion de hardware (WHPX o Hyper-V)' }
    elseif (-not (Test-RamSuficiente $RamLibreMB $RamMinimaMB)) { $motivo = "poca RAM libre ($RamLibreMB MB; minimo $RamMinimaMB MB)" }
    if (-not $motivo) { return @{ Modo = 'emulador'; Motivo = 'listo' } }
    if ($Pedido -eq 'auto' -and $PermitirAlterno -and -not $Pausado) { return @{ Modo = 'web'; Motivo = "emulador no usable: $motivo" } }
    return @{ Modo = 'ninguno'; Motivo = $motivo }
}
