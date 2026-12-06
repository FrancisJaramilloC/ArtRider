# Activa el ciclo continuo. SOLO LO EJECUTA EMILIO: es el unico que crea el interruptor docs\informes-locales\CICLO-ACTIVO.
# Uso:  scripts\activar-ciclo.ps1 -Simular                    (muestra lo que haria; no cambia nada)
#       scripts\activar-ciclo.ps1                             (crea la bandera, desactiva la tarea ArtRider-bucle-codex y registra ArtRider-ciclo)
#       scripts\activar-ciclo.ps1 -SinTarea                   (solo crea la bandera; el ciclo se lanza a mano con scripts\ciclo-continuo.ps1)
# La tarea ArtRider-bucle-codex NO se borra: se desactiva (reversible con desactivar-ciclo.ps1 -RehabilitarBucle). Las dos no pueden convivir
# porque comparten la cola y los worktrees (el ciclo ademas toma el candado del bucle y no arranca si este corre).
# La tarea nueva corre con tu usuario y solo con la sesion de Windows abierta (Codex usa su login guardado).
# Esta version del ciclo NO une PR: los une Emilio con scripts\unir-pr.ps1.
param(
    [ValidatePattern('^([01]\d|2[0-3]):[0-5]\d$')][string]$Hora = '22:00',
    [ValidateRange(30, 720)][int]$MaxMinutos = 480,
    [ValidatePattern('^[A-Za-z0-9._-]{1,60}$')][string]$NombreTarea = 'ArtRider-ciclo',
    [ValidatePattern('^[A-Za-z0-9._-]{1,60}$')][string]$NombreBucle = 'ArtRider-bucle-codex',
    [string]$Raiz = '',
    [switch]$SinTarea,
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = if ($Raiz) { $Raiz } else { Split-Path -Parent $DirectorioScript }
$Bandera = Join-Path $Repo 'docs\informes-locales\CICLO-ACTIVO'
$Ciclo = Join-Path $Repo 'scripts\ciclo-continuo.ps1'

foreach ($requerido in @((Join-Path $Repo 'docs\COLA.md'), $Ciclo)) {
    if (-not (Test-Path -LiteralPath $requerido)) { Write-Output "ACTIVAR: falta $requerido (crea docs\COLA.md desde docs\COLA.plantilla.md y trae develop actualizado)."; exit 1 }
}
if ($Ciclo -match '["'']') { Write-Output 'ACTIVAR: la ruta del repositorio lleva comillas; muevelo antes de programar.'; exit 1 }
$argumentos = "-NoProfile -ExecutionPolicy Bypass -File `"$Ciclo`" -MaxMinutos $MaxMinutos"

Write-Output "Repositorio: $Repo"
Write-Output "Bandera: $Bandera ($(if (Test-Path -LiteralPath $Bandera) { 'ya existe' } else { 'se creara' }))"
if ($SinTarea) { Write-Output 'Tarea programada: no (-SinTarea).' }
else {
    Write-Output "Tarea programada: $NombreTarea, diaria a las $Hora, con -MaxMinutos $MaxMinutos."
    Write-Output "Tarea a desactivar (no se borra): $NombreBucle."
}
if ($Simular) { Write-Output 'SIMULACION: no se cambio nada.'; exit 0 }

New-Item -ItemType Directory -Force (Split-Path -Parent $Bandera) | Out-Null
[IO.File]::WriteAllText($Bandera, "Activado por Emilio $((Get-Date).ToString('s'))`r`n", (New-Object Text.UTF8Encoding $false))
Write-Output 'Bandera creada.'
if ($SinTarea) { exit 0 }

try {
    $accion = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argumentos
    $disparador = New-ScheduledTaskTrigger -Daily -At $Hora
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    $ajustes = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes ($MaxMinutos + 60))
    Register-ScheduledTask -TaskName $NombreTarea -Action $accion -Trigger $disparador -Principal $principal -Settings $ajustes -Description 'Ciclo continuo de ArtRider: tareas de Codex hasta PR revisado. No une.' -Force | Out-Null
    # Primero se registra el ciclo y solo despues se apaga el bucle de las 04:00: si el registro falla, el bucle sigue como estaba.
    if (Get-ScheduledTask -TaskName $NombreBucle -ErrorAction SilentlyContinue) {
        Disable-ScheduledTask -TaskName $NombreBucle | Out-Null
        Write-Output "Tarea $NombreBucle desactivada (reversible)."
    }
    Write-Output "Tarea $NombreTarea registrada. Comprueba: schtasks /Query /TN `"$NombreTarea`" /V /FO LIST"
} catch {
    Write-Output "ACTIVAR: no se pudo programar la tarea ($($_.Exception.Message)). La bandera quedo creada; usa scripts\desactivar-ciclo.ps1 -RehabilitarBucle para deshacer y dejar el bucle de las 04:00 como estaba."
    exit 1
}
exit 0
