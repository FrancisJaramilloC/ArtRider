# Única vía para desplegar una Edge Function en el proyecto REAL: respalda la versión desplegada y luego despliega.
# Uso:  scripts/desplegar-funcion.ps1 -Nombre client-cancel-booking -ProyectoRef <ref> [-Simular]
#       -Raiz <dir> si el código está en un worktree. Requiere la CLI de Supabase con sesión iniciada.
# Revertir: el comando exacto se imprime al final.
param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[a-z0-9-]+$')][string]$Nombre,
    [Parameter(Mandatory = $true)][ValidatePattern('^[a-z]{20}$')][string]$ProyectoRef,
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$Respaldos = 'C:\dev\ArtRider-respaldos'
$Cli = 'supabase@3.5.0'   # version fija: corre con la sesion de produccion
$aviso = Join-Path $PSScriptRoot 'avisar-discord.ps1'

function Stop-Despliegue([string]$Motivo) { Write-Output "NO DESPLEGADO: $Motivo"; exit 1 }

if (-not (Test-Path (Join-Path $Raiz "supabase\functions\$Nombre\index.ts"))) { Stop-Despliegue "no existe la funcion $Nombre." }
if (@(git -C $Raiz status --porcelain -- supabase).Count) { Stop-Despliegue 'hay cambios sin commitear en supabase/.' }
# Solo codigo ya revisado y unido: HEAD debe estar contenido en origin/develop.
git -C $Raiz fetch --quiet origin develop
if ($LASTEXITCODE -ne 0) { Stop-Despliegue 'no se pudo consultar origin/develop.' }
git -C $Raiz merge-base --is-ancestor HEAD origin/develop
if ($LASTEXITCODE -ne 0) { Stop-Despliegue 'este commit no esta en origin/develop: une primero el PR.' }
if ($Simular) { Write-Output 'Listo para desplegar (simulacion, sin conexion).'; exit 0 }

$carpeta = Join-Path $Respaldos ('{0:yyyy-MM-dd_HHmmss}_funcion_{1}' -f (Get-Date), $Nombre)
New-Item -ItemType Directory -Force (Join-Path $carpeta 'supabase') | Out-Null
Copy-Item (Join-Path $Raiz 'supabase\config.toml') (Join-Path $carpeta 'supabase')

pnpm dlx $Cli functions download $Nombre --project-ref $ProyectoRef --workdir $carpeta
$previa = Join-Path $carpeta "supabase\functions\$Nombre\index.ts"
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $previa)) {
    Stop-Despliegue 'no se pudo respaldar la version desplegada. Si la funcion es nueva, la despliega Emilio.'
}

pnpm dlx $Cli functions deploy $Nombre --project-ref $ProyectoRef --workdir $Raiz
if ($LASTEXITCODE -ne 0) { Stop-Despliegue "fallo el despliegue. Respaldo en $carpeta" }

pnpm dlx $Cli functions list --project-ref $ProyectoRef
$commit = git -C $Raiz rev-parse --short HEAD
& $aviso -Mensaje "Funcion $Nombre desplegada ($commit). Respaldo en $carpeta"
Write-Output "Desplegada $Nombre ($commit)."
Write-Output "Revertir (lo ejecuta Emilio): pnpm dlx $Cli functions deploy $Nombre --project-ref $ProyectoRef --workdir `"$carpeta`""
exit 0
