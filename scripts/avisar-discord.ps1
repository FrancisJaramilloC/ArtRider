# Envía un aviso corto a Discord por webhook (no gasta modelo).
# Uso:  scripts/avisar-discord.ps1 -Mensaje "Bloque 1.2 listo para revisar"
#       scripts/avisar-discord.ps1 -Gancho        (ganchos de Claude Code; mensaje fijo)
# La URL sale de DISCORD_WEBHOOK_URL_ARTRIDER (variable de usuario). Nunca falla.
param(
    [string]$Mensaje = '',
    [switch]$Gancho
)

$ErrorActionPreference = 'Stop'
$MaximoCaracteres = 1900

function Hide-Secret([string]$Texto) {
    $patrones = @(
        'eyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]{8,}',               # JWT
        '\b(sb_secret|sb_publishable|sbp|sk|pk|ghp|gho|github_pat)_[\w-]{8,}',
        'https://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/\S+',
        'postgres(ql)?://\S+',
        '[\w.+-]+@[\w-]+\.[\w.-]+',                          # correos
        '\b[A-Fa-f0-9]{32,}\b'
    )
    foreach ($patron in $patrones) { $Texto = $Texto -replace $patron, '[oculto]' }
    return $Texto
}

try {
    $url = $env:DISCORD_WEBHOOK_URL_ARTRIDER
    if (-not $url) { $url = [Environment]::GetEnvironmentVariable('DISCORD_WEBHOOK_URL_ARTRIDER', 'User') }
    if (-not $url) { Write-Output 'Aviso omitido: falta DISCORD_WEBHOOK_URL_ARTRIDER.'; exit 0 }

    if ($Gancho) { $Mensaje = 'Claude espera tu respuesta en la terminal de ArtRider.' }
    if (-not $Mensaje.Trim()) { exit 0 }

    $texto = Hide-Secret "[ArtRider] $Mensaje"
    if ($texto.Length -gt $MaximoCaracteres) { $texto = $texto.Substring(0, $MaximoCaracteres) + '...' }

    $cuerpo = @{ content = $texto; allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Depth 4 -Compress
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-RestMethod -Uri $url -Method Post -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) -TimeoutSec 15 | Out-Null
    Write-Output 'Aviso enviado.'
} catch {
    # No se imprime la excepción: podría incluir la URL del webhook.
    Write-Output 'Aviso no enviado (error de red o de Discord).'
}
exit 0
