# Imprime los comandos para programar (y para quitar) la corrida nocturna del bucle de Codex.
# NO REGISTRA NADA: este script solo escribe texto. Los comandos los ejecuta Emilio, si quiere.
# Uso:  scripts\programar-nocturno.ps1 [-Hora 02:00] [-MaxTareas 3] [-MaxMinutos 120] [-Nombre ArtRider-bucle-codex]
# La tarea corre como el usuario actual y solo con la sesion de Windows abierta: Codex usa el login guardado.
# -Simular se acepta por uniformidad y no cambia nada: este script nunca ejecuta lo que imprime.
param(
    [string]$Hora = '02:00',
    [ValidateRange(1, 3)][int]$MaxTareas = 3,
    [ValidateRange(5, 600)][int]$MaxMinutos = 120,
    [ValidatePattern('^[A-Za-z0-9._-]{1,60}$')][string]$Nombre = 'ArtRider-bucle-codex',
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
$LimiteTr = 261
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = Split-Path -Parent $DirectorioScript
$Bucle = Join-Path $DirectorioScript 'bucle-codex.ps1'

if ($Hora -cnotmatch '^([01]\d|2[0-3]):[0-5]\d$') {
    Write-Output 'PROGRAMAR: la hora debe ser HH:mm de 24 horas, por ejemplo 02:00.'
    exit 1
}
if ($Bucle -match '["'']') {
    Write-Output 'PROGRAMAR: la ruta del script lleva comillas; muevela antes de programarlo.'
    exit 1
}

$argumentos = "-NoProfile -ExecutionPolicy Bypass -File `"$Bucle`" -MaxTareas $MaxTareas -MaxMinutos $MaxMinutos"
$tr = "powershell.exe $argumentos"
if ($tr.Length -ge $LimiteTr) {
    Write-Output "PROGRAMAR: el comando de schtasks mide $($tr.Length) caracteres y el limite de /TR es $LimiteTr. Acorta la ruta del repositorio."
    exit 1
}
$trCmd = $tr.Replace('"', '\"')

Write-Output 'NO SE REGISTRO NADA. Estos son los comandos; ejecutalos tu, en una terminal normal (sin administrador).'
Write-Output "Antes: crea docs\COLA.md desde docs\COLA.plantilla.md, y haz 2 corridas supervisadas del bucle."
Write-Output ''
Write-Output "# 1) Programar (schtasks, SOLO para cmd.exe: el escape \`" de abajo pegado en PowerShell deja barras literales en la tarea; en PowerShell usa la variante 1b). Corre cada dia a las $Hora, como tu usuario y solo con la sesion abierta:"
Write-Output "schtasks /Create /TN `"$Nombre`" /SC DAILY /ST $Hora /RU `"$env:USERNAME`" /IT /F /TR `"$trCmd`""
Write-Output ''
Write-Output '# 1b) Lo mismo con PowerShell (elige una de las dos):'
Write-Output "`$accion = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '$($argumentos.Replace("'", "''"))'"
Write-Output "`$disparador = New-ScheduledTaskTrigger -Daily -At '$Hora'"
Write-Output "`$principal = New-ScheduledTaskPrincipal -UserId `"`$env:USERDOMAIN\`$env:USERNAME`" -LogonType Interactive -RunLevel Limited"
Write-Output "`$ajustes = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes $($MaxMinutos + 60))"
Write-Output "Register-ScheduledTask -TaskName '$Nombre' -Action `$accion -Trigger `$disparador -Principal `$principal -Settings `$ajustes -Description 'Bucle de Codex de ArtRider: llega a PR abierto, no une.'"
Write-Output ''
Write-Output '# 2) Comprobar:'
Write-Output "schtasks /Query /TN `"$Nombre`" /V /FO LIST"
Write-Output ''
Write-Output '# 3) Desprogramar (elige una de las dos):'
Write-Output "schtasks /Delete /TN `"$Nombre`" /F"
Write-Output "Unregister-ScheduledTask -TaskName '$Nombre' -Confirm:`$false"
Write-Output ''
Write-Output '# 4) Parar sin desprogramar: crea el archivo docs\PARAR (ningun bucle toma tareas mientras exista). Para reanudar, borralo.'
Write-Output "New-Item -ItemType File -Path '$(Join-Path $Repo 'docs\PARAR')' | Out-Null"
exit 0
