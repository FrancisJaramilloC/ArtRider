# LO EJECUTA EMILIO, no el agente. Copia la configuración propuesta a .claude/ y prueba los candados.
# Uso:  powershell -ExecutionPolicy Bypass -File scripts\aplicar-config-claude.ps1
# Revertir: git restore .claude ; Remove-Item -Recurse .claude\agents
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$origen = Join-Path $repo 'docs\flujo-automatico\claude'
$destino = Join-Path $repo '.claude'

Set-Location $repo
$rama = git branch --show-current
if ($rama -ne 'chore/flujo-automatico') { Write-Output "Estas en '$rama'; cambia a chore/flujo-automatico."; exit 1 }

New-Item -ItemType Directory -Force (Join-Path $destino 'agents'), (Join-Path $destino 'hooks\lib') | Out-Null
Copy-Item (Join-Path $origen 'settings.json') $destino -Force
Copy-Item (Join-Path $origen 'agents\*.md') (Join-Path $destino 'agents') -Force
Copy-Item (Join-Path $origen 'hooks\*.mjs') (Join-Path $destino 'hooks') -Force
Copy-Item (Join-Path $origen 'hooks\lib\*.mjs') (Join-Path $destino 'hooks\lib') -Force

node --test .claude/hooks/hooks.test.mjs | Select-Object -Last 9
if ($LASTEXITCODE -ne 0) { Write-Output 'LAS PRUEBAS FALLAN: ejecuta "git restore .claude" y pega esta salida.'; exit 1 }
git status --short .claude
Write-Output 'Aplicado. Cierra la sesion de Claude y abre otra con scripts\iniciar-claude.ps1.'
