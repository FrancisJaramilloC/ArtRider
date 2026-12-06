# Consulta y actualiza la cola local docs/COLA.md (plantilla: docs/COLA.plantilla.md).
# Uso:  scripts\cola.ps1 -Accion listar
#       scripts\cola.ps1 -Accion siguiente -Dueno codex
#       scripts\cola.ps1 -Accion tomar -Dueno codex          (la marca "en curso")
#       scripts\cola.ps1 -Accion tomar -Dueno claude -RaizFichas <repo>   (ademas, no toma tareas cuyo alcance choque con otra activa)
#       scripts\cola.ps1 -Accion actualizar -Id t01 -Estado hecha [-Rama fix/x] [-Notas "..."]
# -Simular no escribe nada. Si existe docs/PARAR, "tomar" no toma ninguna.
param(
    [ValidateSet('listar', 'siguiente', 'tomar', 'actualizar')][string]$Accion = 'listar',
    [ValidateSet('', 'codex', 'claude', 'emilio')][string]$Dueno = '',
    [string]$Id = '',
    [string]$Estado = '',
    [string]$Rama = '',
    [string]$Notas,
    [string]$Ruta = '',
    [string]$RaizFichas = '',
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
# $PSScriptRoot no se usa dentro de param(): llega vacio en algunos procesos de Windows PowerShell 5.1.
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Raiz = Split-Path -Parent $DirectorioScript
. (Join-Path $DirectorioScript 'lib\cola-funciones.ps1')
if (-not $Ruta) { $Ruta = Join-Path $Raiz 'docs\COLA.md' }
$RutaParar = Join-Path (Split-Path -Parent $Ruta) 'PARAR'

try {
    if (-not (Test-Path -LiteralPath $Ruta)) { throw 'No existe la cola: copia docs/COLA.plantilla.md a docs/COLA.md.' }
    if ($Accion -in 'siguiente', 'tomar' -and -not $Dueno) { throw 'Falta -Dueno.' }
    if ($Accion -eq 'actualizar' -and -not $Id) { throw 'Falta -Id.' }
    $tarea = $null
    switch ($Accion) {
        'listar' { Get-Cola -Ruta $Ruta | ForEach-Object { Format-FilaCola $_ } }
        'siguiente' { $tarea = Select-SiguienteSinConflicto @(Get-Cola -Ruta $Ruta) $Dueno @() $RaizFichas }
        'tomar' {
            if ($Simular) {
                if (Test-Path -LiteralPath $RutaParar) { Write-Output 'SIMULACION: existe PARAR; no se tomaria ninguna.'; exit 0 }
                $tarea = Select-SiguienteSinConflicto @(Get-Cola -Ruta $Ruta) $Dueno @() $RaizFichas
                Write-Output 'SIMULACION: no se escribio nada.'
            } else { $tarea = Invoke-TomarTarea -Ruta $Ruta -Dueno $Dueno -RutaParar $RutaParar -RaizFichas $RaizFichas }
        }
        'actualizar' {
            if ($Simular) { Write-Output "SIMULACION: se actualizaria '$Id'; no se escribio nada." }
            else {
                $cambios = @{ Ruta = $Ruta; Id = $Id; Estado = $Estado; Rama = $Rama }
                if ($PSBoundParameters.ContainsKey('Notas')) { $cambios.Notas = $Notas }
                Set-TareaCola @cambios
                Write-Output "Cola actualizada: $Id"
            }
        }
    }
    if ($tarea) { Write-Output (Format-FilaCola $tarea) }
    elseif ($Accion -in 'siguiente', 'tomar') { Write-Output 'Sin tarea disponible.' }
    exit 0
} catch {
    Write-Output "COLA: $($_.Exception.Message)"
    exit 1
}
