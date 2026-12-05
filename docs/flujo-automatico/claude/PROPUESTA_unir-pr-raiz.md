# Propuesta: arreglar `$PSScriptRoot` vacío en `scripts/unir-pr.ps1`

Estado: propuesta. No está aplicada; los scripts del flujo solo los cambia Emilio.

## Síntoma

Al lanzar el script desde el sandbox de Claude (`powershell -NoProfile -ExecutionPolicy Bypass -File scripts\unir-pr.ps1 ...`) falla antes de hacer nada:

```
Split-Path : Cannot bind argument to parameter 'Path' because it is an empty string.
At scripts\unir-pr.ps1:10 char:41
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot)
```

## Causa (probable, no confirmada)

Línea 10, dentro de `param(...)`: el valor por defecto de `$Raiz` usa `$PSScriptRoot`. En Windows PowerShell 5.1, cuando el script se lanza desde ciertos procesos (el sandbox de Claude), `$PSScriptRoot` todavía está vacío al evaluar los valores por defecto de `param`, y `Split-Path` rechaza la cadena vacía. Más abajo en el script `$PSScriptRoot` sí funciona (se usa en `Join-Path $PSScriptRoot 'verificar.ps1'`).

## Arreglo propuesto

Quitar el valor por defecto de `param` y calcular `$Raiz` justo después del bloque `param`, con respaldo a `$MyInvocation`:

```powershell
param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [string]$Informe = '',
    [switch]$SinRevision,
    [string]$Raiz = ''
)

$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $Raiz) { $Raiz = Split-Path -Parent $DirectorioScript }
```

Y en el resto del script, sustituir `$PSScriptRoot` por `$DirectorioScript` (hoy solo aparece en `Join-Path $PSScriptRoot 'verificar.ps1'`).

## Mismo patrón en otros scripts

Revisar `scripts/aplicar-sql.ps1`, `desplegar-funcion.ps1`, `verificar.ps1` y `verificar-periodico.ps1`: si usan `$PSScriptRoot` dentro de `param(...)`, aplicar el mismo cambio.

## Cómo comprobarlo

1. `powershell -NoProfile -File scripts\unir-pr.ps1 -Pr 1` debe llegar al mensaje «NO SE UNE el PR #1: ...» (o leer el PR), sin el error de `Split-Path`.
2. Desde el sandbox de Claude, el mismo comando debe pasar de la línea 10.

## Reversión

Restaurar la versión anterior del script con `git checkout -- scripts/unir-pr.ps1` (antes de commitear) o revertir el commit.
