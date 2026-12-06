# Prueba de humo de la app en un emulador de Android, sin interfaz manual. Solo pantallas publicas:
# la base de Supabase es PRODUCCION, asi que no se inicia sesion ni se envia nada.
# Uso:  scripts\probar-emulador.ps1 -Simular                 (dice que haria y que falta; no arranca nada)
#       scripts\probar-emulador.ps1                          (modo auto: emulador; si no se puede, Playwright con Expo web)
#       scripts\probar-emulador.ps1 -Modo web                (solo el plan alterno: pnpm exec playwright, proyecto publico-pixel-7)
#       scripts\probar-emulador.ps1 -Pausar | -Reanudar      (apaga el emulador y lo bloquea, o lo desbloquea)
# Flujo del emulador: arranca el AVD sin ventana (RAM y nucleos acotados, prioridad baja) -> espera el arranque ->
# Expo (pnpm exec expo start --android) -> abre la pantalla de bienvenida -> volcado de uiautomator y busca el texto
# esperado -> captura en docs\informes-locales\emulador-humo.png -> avisa por Discord -> apaga todo.
# Topes: -MaxMinutos (total), -RamMinimaLibreMB (no arranca por debajo), -Nucleos y -MemoriaMB del emulador.
# Salida: 0 OK | 1 fallo de la prueba | 2 no se puede probar (ni emulador ni plan alterno) | 3 pausado.
# No instala nada por su cuenta (solo expo start --android instala Expo Go en el emulador si falta). Si falta algo, lo dice con el paso exacto (ver docs\propuestas\ciclo-continuo.md, Fase 1).
param(
    [ValidateSet('auto', 'emulador', 'web')][string]$Modo = 'auto',
    [string]$Avd = 'Pixel6_API34',
    [ValidateRange(2, 30)][int]$MaxMinutos = 12,
    [ValidateRange(1024, 16384)][int]$RamMinimaLibreMB = 3000,
    [ValidateRange(1, 4)][int]$Nucleos = 2,
    [ValidateRange(1024, 3072)][int]$MemoriaMB = 1536,
    [ValidateRange(1024, 65535)][int]$PuertoMetro = 8081,
    [ValidateSet(5556, 5558, 5560)][int]$PuertoEmulador = 5556,
    [string]$TextoEsperado = 'Continuar con correo',
    [string]$Raiz = '',
    [switch]$SinAlterno,
    [switch]$Mantener,
    [switch]$Pausar,
    [switch]$Reanudar,
    [switch]$SinAvisar,
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = if ($Raiz) { $Raiz } else { Split-Path -Parent $DirectorioScript }
. (Join-Path $DirectorioScript 'ciclo\emulador-funciones.ps1')
$Informes = Join-Path $Repo 'docs\informes-locales'
$Movil = Join-Path $Repo 'artrider-mobile'
$Sdk = Get-SdkAndroid
$Reloj = [Diagnostics.Stopwatch]::StartNew()

function Send-AvisoEmulador([string]$Mensaje, [string]$Nivel) {
    if ($SinAvisar) { return }
    $extra = if ($Simular) { @('-Simular') } else { @() }
    $r = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $DirectorioScript 'avisar-discord.ps1') -Mensaje $Mensaje -Nivel $Nivel @extra 2>&1 | Out-String
    if ($Simular) { Write-Output $r.Trim() }
}

function Stop-Arbol([int]$ProcesoId) { if ($ProcesoId) { & taskkill /PID $ProcesoId /T /F 2>&1 | Out-Null } }

# Solo apaga el emulador propio (puerto 5556 por defecto, nunca el 5554 de Android Studio) y su arbol de procesos.
function Stop-Emulador {
    $adb = Join-Path $Sdk 'platform-tools\adb.exe'
    if (Test-Path -LiteralPath $adb) { & $adb -s "emulator-$PuertoEmulador" emu kill 2>&1 | Out-Null }
    if ($script:procEmulador) { Stop-Arbol $script:procEmulador.Id }
}

function Exit-Prueba([int]$Codigo, [string]$Linea, [string]$Nivel = 'info') {
    Write-Output $Linea
    Send-AvisoEmulador $Linea $Nivel
    exit $Codigo
}

function Test-AgotadoTiempo { return ($Reloj.Elapsed.TotalMinutes -ge $MaxMinutos) }

if ($Pausar) {
    if ($Simular) { Write-Output 'SIMULACION: se crearia PAUSAR-EMULADOR y se apagaria el emulador propio; no se escribio nada.'; exit 3 }
    New-Item -ItemType Directory -Force $Informes | Out-Null
    [IO.File]::WriteAllText((Get-RutaPausaEmulador $Repo), "pausado $(Get-Date -Format s)`n")
    if ($Sdk) { Stop-Emulador }
    Write-Output 'EMULADOR: pausado (existe docs\informes-locales\PAUSAR-EMULADOR); no arrancara hasta -Reanudar.'
    exit 3
}
if ($Reanudar) {
    if ($Simular) { Write-Output 'SIMULACION: se borraria PAUSAR-EMULADOR; no se escribio nada.'; exit 0 }
    Remove-Item -LiteralPath (Get-RutaPausaEmulador $Repo) -Force -ErrorAction SilentlyContinue
    Write-Output 'EMULADOR: reanudado (se borro PAUSAR-EMULADOR).'
    exit 0
}

# --- Diagnostico: que hay y que falta ---
$faltantes = @(Get-FaltantesEmulador $Sdk $Avd)
$acelerado = if ($faltantes.Count) { $false } else { Test-AceleracionEmulador $Sdk }
$ramLibre = Get-RamLibreMB
$pausado = Test-PausaEmulador $Repo
$decision = Select-ModoPrueba $Modo $faltantes $acelerado $ramLibre $RamMinimaLibreMB $pausado (-not $SinAlterno)

if ($Simular) {
    Write-Output "SIMULACION de probar-emulador (no arranca nada, no escribe)."
    Write-Output "SDK: $(if ($Sdk) { 'encontrado' } else { 'no encontrado' }) | AVD: $Avd | faltan: $(if ($faltantes.Count) { $faltantes -join '; ' } else { 'nada' })"
    Write-Output "Aceleracion: $acelerado | RAM libre: $ramLibre MB (minimo $RamMinimaLibreMB) | pausa: $pausado"
    Write-Output "Topes: $MaxMinutos min, $Nucleos nucleos, $MemoriaMB MB, prioridad baja. Modo elegido: $($decision.Modo) ($($decision.Motivo))."
    switch ($decision.Modo) {
        'emulador' { Write-Output "Haria: emulador sin ventana -> expo start --android -> exp://10.0.2.2:$PuertoMetro/--/welcome -> buscar '$TextoEsperado' en uiautomator -> captura." }
        'web' { Write-Output 'Haria: pnpm exec playwright test --project=publico-pixel-7 (Expo web en el puerto 8082).' }
        default { Write-Output 'No haria nada: no se puede probar ahora.' }
    }
    Send-AvisoEmulador "Simulacion de probar-emulador: modo $($decision.Modo)." 'info'
    exit 0
}

if ($decision.Modo -eq 'ninguno') {
    $codigo = if ($pausado) { 3 } else { 2 }
    Exit-Prueba $codigo "EMULADOR: NO SE PUEDE PROBAR | $($decision.Motivo)" 'alerta'
}

# --- Plan alterno: Playwright con Expo web, solo pantallas publicas ---
if ($decision.Modo -eq 'web') {
    Write-Output "EMULADOR: usando el plan alterno ($($decision.Motivo))."
    New-Item -ItemType Directory -Force $Informes | Out-Null
    $logPw = Join-Path $Informes 'emulador-playwright.log'
    $procPw = Start-Process -FilePath 'pnpm.cmd' -ArgumentList @('exec', 'playwright', 'test', '--project=publico-pixel-7', '--reporter=line') `
        -WorkingDirectory $Movil -WindowStyle Hidden -PassThru -RedirectStandardOutput $logPw -RedirectStandardError "$logPw.err"
    $null = $procPw.Handle
    # El tope -MaxMinutos tambien vale aqui: si se agota, se mata el arbol de procesos (pnpm, node, navegador).
    if (-not $procPw.WaitForExit([int]($MaxMinutos * 60 * 1000))) {
        Stop-Arbol $procPw.Id
        Exit-Prueba 1 "PRUEBA: FALLO | Playwright supero los $MaxMinutos min y se detuvo" 'alerta'
    }
    $null = $procPw.Handle   # en Windows PowerShell 5.1 ExitCode sale vacio si no se lee el Handle antes
    $codigoPw = $procPw.ExitCode
    if ($codigoPw -eq 0) { Exit-Prueba 0 'PRUEBA: OK | Playwright publico-pixel-7 (Expo web)' }
    $salida = if (Test-Path -LiteralPath $logPw) { [IO.File]::ReadAllText($logPw) } else { '' }
    $cola = (($salida -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -Last 6) -join ' / '
    Exit-Prueba 1 "PRUEBA: FALLO | Playwright publico-pixel-7: $cola" 'alerta'
}

# --- Emulador ---
$env:ANDROID_HOME = $Sdk
$env:ANDROID_SDK_ROOT = $Sdk
$env:PATH = "$(Join-Path $Sdk 'platform-tools');$(Join-Path $Sdk 'emulator');$env:PATH"
$adb = Join-Path $Sdk 'platform-tools\adb.exe'
$script:procEmulador = $null
$procMetro = $null
try {
    New-Item -ItemType Directory -Force $Informes | Out-Null
    $argsEmu = Get-ArgumentosEmulador $Avd $Nucleos $MemoriaMB $PuertoEmulador
    $script:procEmulador = Start-Process -FilePath (Join-Path $Sdk 'emulator\emulator.exe') -ArgumentList $argsEmu -WindowStyle Hidden -PassThru
    Start-Sleep -Seconds 5
    $propios = @($script:procEmulador.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($script:procEmulador.Id)" -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessId })
    foreach ($id in $propios) { try { (Get-Process -Id $id -ErrorAction Stop).PriorityClass = 'BelowNormal' } catch { } }

    $arranco = $false
    while (-not (Test-AgotadoTiempo)) {
        if (Test-PausaEmulador $Repo) { Exit-Prueba 3 'EMULADOR: pausado durante el arranque.' 'alerta' }
        if ($script:procEmulador.HasExited) { Exit-Prueba 1 'PRUEBA: FALLO | el emulador se cerro al arrancar' 'alerta' }
        $listo = (& $adb -s "emulator-$PuertoEmulador" shell getprop sys.boot_completed 2>$null | Out-String).Trim()
        if ($listo -eq '1') { $arranco = $true; break }
        Start-Sleep -Seconds 5
    }
    if (-not $arranco) { Exit-Prueba 1 'PRUEBA: FALLO | el emulador no arranco a tiempo' 'alerta' }

    # Expo: instala Expo Go en el emulador si falta y abre el proyecto.
    $logMetro = Join-Path $Informes 'emulador-metro.log'
    $env:CI = '1'
    $procMetro = Start-Process -FilePath 'pnpm.cmd' -ArgumentList @('exec', 'expo', 'start', '--android', '--port', "$PuertoMetro") `
        -WorkingDirectory $Movil -WindowStyle Hidden -PassThru -RedirectStandardOutput $logMetro -RedirectStandardError "$logMetro.err"
    $encontrado = $false
    $ultimaAbierta = [datetime]::MinValue
    while (-not (Test-AgotadoTiempo) -and -not $encontrado) {
        if (Test-PausaEmulador $Repo) { Exit-Prueba 3 'EMULADOR: pausado durante la prueba.' 'alerta' }
        if ($procMetro.HasExited) { Exit-Prueba 1 'PRUEBA: FALLO | Expo se cerro (ver docs\informes-locales\emulador-metro.log)' 'alerta' }
        if (((Get-Date) - $ultimaAbierta).TotalSeconds -ge 45) {
            & $adb -s "emulator-$PuertoEmulador" shell am start -a android.intent.action.VIEW -d "exp://10.0.2.2:$PuertoMetro/--/welcome" 2>&1 | Out-Null
            $ultimaAbierta = Get-Date
        }
        Start-Sleep -Seconds 10
        & $adb -s "emulator-$PuertoEmulador" shell uiautomator dump /sdcard/ui.xml 2>&1 | Out-Null
        $xml = (& $adb -s "emulator-$PuertoEmulador" exec-out cat /sdcard/ui.xml 2>$null | Out-String)
        $encontrado = Test-TextoEnVolcadoUi $xml $TextoEsperado
    }
    if (-not $encontrado) { Exit-Prueba 1 "PRUEBA: FALLO | no aparecio '$TextoEsperado' en el emulador a tiempo" 'alerta' }
    & $adb -s "emulator-$PuertoEmulador" shell screencap -p /sdcard/humo.png 2>&1 | Out-Null
    & $adb -s "emulator-$PuertoEmulador" pull /sdcard/humo.png (Join-Path $Informes 'emulador-humo.png') 2>&1 | Out-Null
    Exit-Prueba 0 "PRUEBA: OK | emulador $Avd, pantalla de bienvenida visible ($([int]$Reloj.Elapsed.TotalMinutes) min)"
} finally {
    if ($procMetro) { Stop-Arbol $procMetro.Id }
    if (-not $Mantener) { Stop-Emulador }
}
