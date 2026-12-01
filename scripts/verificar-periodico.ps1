# Corrida completa sobre origin/develop en un checkout aparte. Avisa a Discord solo si falla.
# No usa secretos de GitHub ni toca el checkout principal.
$ErrorActionPreference = 'Continue'
$repo = Split-Path -Parent $PSScriptRoot
$copia = Join-Path (Split-Path -Parent $repo) 'ArtRider-verificacion'

function Stop-ConAviso([string]$Motivo) {
    & (Join-Path $PSScriptRoot 'avisar-discord.ps1') -Mensaje "Verificacion periodica en develop: $Motivo"
    Write-Output $Motivo
    exit 1
}

git -C $repo fetch --quiet origin develop
if ($LASTEXITCODE -ne 0) { Stop-ConAviso 'no se pudo hacer fetch.' }
if (Test-Path $copia) { git -C $copia switch --quiet --detach origin/develop }
else { git -C $repo worktree add --quiet --detach $copia origin/develop }
if ($LASTEXITCODE -ne 0) { Stop-ConAviso 'no se pudo preparar el checkout.' }

Push-Location (Join-Path $copia 'artrider-mobile')
$instalacion = cmd /d /c 'pnpm install --frozen-lockfile 2>&1'
$instalo = ($LASTEXITCODE -eq 0)
Pop-Location
if (-not $instalo) { Stop-ConAviso ("fallo pnpm install.`n" + (($instalacion | Select-Object -Last 8) -join "`n")) }

$resultado = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'verificar.ps1') -Raiz $copia
if ($LASTEXITCODE -ne 0) { Stop-ConAviso (($resultado | Select-Object -First 12) -join "`n") }
Write-Output 'OK'
