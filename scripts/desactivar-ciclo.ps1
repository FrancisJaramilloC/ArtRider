# Desactiva el ciclo continuo. Lo ejecuta Emilio (o cualquiera: solo apaga).
# Uso:  scripts\desactivar-ciclo.ps1 -Simular                 (muestra lo que haria; no cambia nada)
#       scripts\desactivar-ciclo.ps1                          (borra la bandera CICLO-ACTIVO y quita la tarea ArtRider-ciclo)
#       scripts\desactivar-ciclo.ps1 -RehabilitarBucle        (ademas vuelve a activar la tarea ArtRider-bucle-codex)
#       scripts\desactivar-ciclo.ps1 -LevantarParada          (limpia la parada guardada en el estado del ciclo y el archivo docs\PARAR)
# Sin la bandera el ciclo no arranca y uno en marcha termina su tarea y se detiene. Para una parada de emergencia basta crear docs\PARAR.
param(
    [ValidatePattern('^[A-Za-z0-9._-]{1,60}$')][string]$NombreTarea = 'ArtRider-ciclo',
    [ValidatePattern('^[A-Za-z0-9._-]{1,60}$')][string]$NombreBucle = 'ArtRider-bucle-codex',
    [string]$Raiz = '',
    [switch]$RehabilitarBucle,
    [switch]$LevantarParada,
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = if ($Raiz) { $Raiz } else { Split-Path -Parent $DirectorioScript }
$Bandera = Join-Path $Repo 'docs\informes-locales\CICLO-ACTIVO'
$Estado = Join-Path $Repo 'docs\informes-locales\ciclo-estado.json'
$Parar = Join-Path $Repo 'docs\PARAR'
$Utf8 = New-Object Text.UTF8Encoding $false

Write-Output "Bandera: $(if (Test-Path -LiteralPath $Bandera) { 'existe, se borrara' } else { 'no existe' })"
Write-Output "Tarea ${NombreTarea}: se quitara si existe."
if ($RehabilitarBucle) { Write-Output "Tarea ${NombreBucle}: se volvera a activar." }
if ($LevantarParada) { Write-Output 'Parada guardada y docs\PARAR: se limpiaran.' }
if ($Simular) { Write-Output 'SIMULACION: no se cambio nada.'; exit 0 }

if (Test-Path -LiteralPath $Bandera) { Remove-Item -LiteralPath $Bandera -Force }
try {
    if (Get-ScheduledTask -TaskName $NombreTarea -ErrorAction SilentlyContinue) { Unregister-ScheduledTask -TaskName $NombreTarea -Confirm:$false }
    if ($RehabilitarBucle -and (Get-ScheduledTask -TaskName $NombreBucle -ErrorAction SilentlyContinue)) { Enable-ScheduledTask -TaskName $NombreBucle | Out-Null }
} catch {
    Write-Output "DESACTIVAR: la bandera se borro, pero las tareas programadas fallaron ($($_.Exception.Message)). Revisa schtasks /Query."
    exit 1
}
if ($LevantarParada) {
    if (Test-Path -LiteralPath $Estado) {
        try {
            $datos = [IO.File]::ReadAllText($Estado) | ConvertFrom-Json
            $datos.Parada = ''; $datos.FallosSeguidos = 0
            [IO.File]::WriteAllText($Estado, ($datos | ConvertTo-Json -Depth 4), $Utf8)
        } catch { Write-Output 'DESACTIVAR: el estado del ciclo es ilegible; borralo a mano (docs\informes-locales\ciclo-estado.json).'; exit 1 }
    }
    if (Test-Path -LiteralPath $Parar) { Remove-Item -LiteralPath $Parar -Force }
}
Write-Output 'Ciclo desactivado.'
exit 0
