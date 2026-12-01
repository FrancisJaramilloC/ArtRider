# Arranca Claude Code para ArtRider con el canal de Discord propio. Sin --continue.
# Uso:  powershell -File C:\dev\ArtRider\scripts\iniciar-claude.ps1
#       ... -Comprobar   (solo muestra qué bot y qué lista permitida se usarían)
param([switch]$Comprobar)

$ErrorActionPreference = 'Stop'
$BotEsperado = 'ArtRider Bot'
$Repo = 'C:\dev\ArtRider'

$token = [Environment]::GetEnvironmentVariable('DISCORD_BOT_TOKEN_ARTRIDER', 'User')
if (-not $token) { Write-Output 'Falta la variable de usuario DISCORD_BOT_TOKEN_ARTRIDER.'; exit 1 }

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $bot = Invoke-RestMethod -Uri 'https://discord.com/api/v10/users/@me' `
        -Headers @{ Authorization = "Bot $token" } -TimeoutSec 15
} catch { Write-Output 'Discord no acepta el token de ArtRider (o no hay red).'; exit 1 }
if ($bot.username -ne $BotEsperado) { Write-Output "El token es de '$($bot.username)', no de '$BotEsperado'."; exit 1 }

# Carpeta de estado propia: no comparte token, lista permitida ni adjuntos con LoxaPuffs.
$estadoGlobal = Join-Path $HOME '.claude\channels\discord'
$estado = Join-Path $HOME '.claude\channels\discord-artrider'
$acceso = Join-Path $estado 'access.json'
if (-not (Test-Path $acceso)) {
    New-Item -ItemType Directory -Force $estado | Out-Null
    Copy-Item (Join-Path $estadoGlobal 'access.json') $acceso
}
$lista = Get-Content $acceso -Raw | ConvertFrom-Json
$cuentas = @($lista.allowFrom)
$finales = ($cuentas | ForEach-Object { '...' + $_.Substring($_.Length - 4) }) -join ', '
Write-Output "Bot: $($bot.username)"
Write-Output "Politica de DM: $($lista.dmPolicy). Cuentas permitidas: $($cuentas.Count) ($finales)"
if ($lista.dmPolicy -ne 'allowlist' -or $cuentas.Count -ne 1) {
    Write-Output "La lista debe ser 'allowlist' con una sola cuenta (la tuya). Revisa $acceso"; exit 1
}
if ($Comprobar) { exit 0 }

$env:DISCORD_STATE_DIR = $estado
$env:DISCORD_BOT_TOKEN = $token
Set-Location $Repo
# --permission-mode auto va aquí porque Claude Code lo ignora en el settings.json del proyecto.
# Las reglas de denegar y los hooks siguen aplicando en este modo.
claude --model claude-sonnet-5-5 --permission-mode auto --channels plugin:discord@claude-plugins-official
