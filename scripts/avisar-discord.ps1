# Envía un aviso corto a Discord por webhook (no gasta modelo).
# Uso:  scripts/avisar-discord.ps1 -Mensaje "Bloque 1.2 listo para revisar"
#       scripts/avisar-discord.ps1 -Gancho        (ganchos de Claude Code; mensaje fijo)
#       scripts/avisar-discord.ps1 -Mensaje "..." -Nivel alerta -Simular   (no envia, muestra el texto)
# La URL sale de ARTRIDER_DISCORD_WEBHOOK, de DISCORD_WEBHOOK_URL_ARTRIDER (variables de usuario)
# o de %USERPROFILE%\.artrider\discord-webhook.txt, fuera del repo. Nunca falla.
param(
    [string]$Mensaje = '',
    [switch]$Gancho,
    [string]$Nivel = 'info',
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'
$VerbosePreference = 'SilentlyContinue'
$DebugPreference = 'SilentlyContinue'
$ErroresPrevios = $Error.Count
$MaximoCaracteres = 1900

function Hide-Secret([string]$Texto) {
    $patrones = @(
        'eyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]{8,}',               # JWT
        '\b(sb_secret|sb_publishable|sbp|sk|pk|ghp|gho|github_pat)_[\w-]{8,}',
        'https://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/\S+',
        'postgres(ql)?://\S+',
        '[\w.+-]+@[\w-]+\.[\w.-]+',                          # correos
        '\b[A-Fa-f0-9]{32,}\b',
        '(?<!\w)[A-Za-z]:[\x5C/][^\s''"]+',                    # rutas absolutas
        '(?<![\w.:/])/[A-Za-z]/[^\s''"]*',                   # rutas estilo /c/...
        '\\\\[^\s''"]+'                                      # rutas de red
    )
    foreach ($patron in $patrones) { $Texto = $Texto -replace $patron, '[oculto]' }
    return $Texto
}

try {
    if ($Gancho) { $Mensaje = 'Claude espera tu respuesta en la terminal de ArtRider.' }
    if (-not $Mensaje.Trim()) { exit 0 }

    if (@('info', 'alerta', 'parada') -notcontains $Nivel) { $Nivel = 'info' }
    $marca = @{ info = ''; alerta = 'ALERTA: '; parada = 'PARADA: ' }[$Nivel]
    $texto = Hide-Secret "[ArtRider] $marca$Mensaje"
    if ($texto.Length -gt $MaximoCaracteres) { $texto = $texto.Substring(0, $MaximoCaracteres) + '...' }
    if ($Simular) { Write-Output "SIMULACION, no se envia: $texto"; exit 0 }

    $url = $env:ARTRIDER_DISCORD_WEBHOOK
    if (-not $url) { $url = [Environment]::GetEnvironmentVariable('ARTRIDER_DISCORD_WEBHOOK', 'User') }
    if (-not $url) { $url = $env:DISCORD_WEBHOOK_URL_ARTRIDER }
    if (-not $url) { $url = [Environment]::GetEnvironmentVariable('DISCORD_WEBHOOK_URL_ARTRIDER', 'User') }
    $archivo = Join-Path $env:USERPROFILE '.artrider\discord-webhook.txt'
    if (-not $url -and (Test-Path -LiteralPath $archivo)) { $url = ([IO.File]::ReadAllText($archivo)).Trim() }
    if (-not $url) { Write-Output 'Aviso omitido: falta el webhook.'; exit 0 }

    $cuerpo = @{ content = $texto; allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 4 -Compress
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-RestMethod -Uri $url -Method Post -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) -TimeoutSec 15 -Verbose:$false -Debug:$false | Out-Null
    Write-Output 'Aviso enviado.'
} catch {
    # No se imprime la excepción: podría incluir la URL del webhook.
    Write-Output 'Aviso no enviado (error de red o de Discord).'
} finally {
    Remove-Variable -Name url, cuerpo -ErrorAction SilentlyContinue
    while ($Error.Count -gt $ErroresPrevios) { $Error.RemoveAt(0) }
}
exit 0
