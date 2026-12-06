# Propuesta: niveles y simulación en `scripts/avisar-discord.ps1`

Estado: propuesta, sin aplicar. El candado de `.claude/` solo deja que Emilio cambie ese script, y no se creó uno paralelo para no rodearlo. Mientras tanto el bucle usa el script actual y pone el nivel al principio del mensaje.

## Qué cambia

- `-Nivel info|alerta|parada` (por defecto `info`).
- `-Simular`: muestra el texto final y no envía nada.
- La URL se lee de `ARTRIDER_DISCORD_WEBHOOK`; si falta, de `DISCORD_WEBHOOK_URL_ARTRIDER` (la actual, que sigue valiendo) y, por último, del archivo `%USERPROFILE%\.artrider\discord-webhook.txt`, fuera del repo.
- Se ocultan también las rutas absolutas.
- `-Gancho` y `-Mensaje` siguen igual.

## Cambios en el código

1. En `param(...)`, añadir:

```powershell
    [ValidateSet('info', 'alerta', 'parada')][string]$Nivel = 'info',
    [switch]$Simular
```

2. En la lista `$patrones` de `Hide-Secret`, añadir:

```powershell
        '[A-Za-z]:\\[^\s''"]+'                               # rutas absolutas
        '\\\\[^\s''"]+'                                      # rutas de red
```

(cuidando las comas entre elementos).

3. Sustituir las líneas que obtienen `$url` y la que arma `$texto` por:

```powershell
    if ($Gancho) { $Mensaje = 'Claude espera tu respuesta en la terminal de ArtRider.' }
    if (-not $Mensaje.Trim()) { exit 0 }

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
```

## Cómo aplicarlo y comprobarlo

Dónde: terminal en `C:\dev\ArtRider`, en una rama nueva.

```powershell
powershell -NoProfile -File scripts\avisar-discord.ps1 -Mensaje "prueba C:\algo\x.txt" -Nivel alerta -Simular
```

Esperado: `SIMULACION, no se envia: [ArtRider] ALERTA: prueba [oculto]`. Repetir con `pwsh`.

Después de aplicarlo, avisar a Claude para que el bucle pase `-Nivel` y `-Simular`.

## Reversión

`git checkout -- scripts/avisar-discord.ps1` antes del commit, o revertir el commit.
