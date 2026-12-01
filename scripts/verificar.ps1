# Verificación única para los agentes: tipos, lint y pruebas, con salida mínima.
# Uso:  scripts/verificar.ps1               (este repo)
#       scripts/verificar.ps1 -Raiz <dir>   (otro checkout, por ejemplo un worktree)
# Salida: "OK" o las últimas líneas útiles (máximo 40). Código de salida 0 o 1.
# No instala nada ni modifica package.json ni el lockfile.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$MaximoLineas = 40
$movil = Join-Path $Raiz 'artrider-mobile'

function Invoke-Paso([string]$Carpeta, [string]$Comando) {
    Push-Location $Carpeta
    try {
        # cmd fusiona stderr sin que PowerShell 5.1 lo convierta en errores.
        $salida = cmd /d /c "$Comando 2>&1"
        return @{ Ok = ($LASTEXITCODE -eq 0); Salida = @($salida) }
    } finally { Pop-Location }
}

function Stop-ConFallo([string]$Paso, [string[]]$Lineas) {
    $utiles = @($Lineas | Where-Object { $_ -and $_.Trim() } |
        Where-Object { $_ -notmatch 'ExperimentalWarning|trace-warnings|^Node\.js v|^\s+at .*node:internal' })
    Write-Output "FALLO: $Paso"
    $utiles | Select-Object -Last ($MaximoLineas - 1) | ForEach-Object { Write-Output $_ }
    exit 1
}

try {
    if (-not (Test-Path (Join-Path $movil 'node_modules'))) {
        Stop-ConFallo 'dependencias' @('Falta node_modules en artrider-mobile: ejecuta pnpm install --frozen-lockfile')
    }

    $tsc = Invoke-Paso $movil 'pnpm exec tsc --noEmit --pretty false'
    if (-not $tsc.Ok) { Stop-ConFallo 'tipos (tsc)' $tsc.Salida }

    if (Test-Path (Join-Path $movil 'eslint.config.js')) {
        $lint = Invoke-Paso $movil 'pnpm exec eslint . --quiet --format json'
        if (-not $lint.Ok) {
            $json = $lint.Salida | Where-Object { $_.StartsWith('[') } | Select-Object -Last 1
            if (-not $json) { Stop-ConFallo 'lint' $lint.Salida }
            $errores = foreach ($archivo in ($json | ConvertFrom-Json)) {
                foreach ($m in $archivo.messages) {
                    $ruta = $archivo.filePath.Replace("$movil\", '')
                    "{0}:{1} {2} {3}" -f $ruta, $m.line, $m.ruleId, ($m.message -split "`n")[0]
                }
            }
            if (-not $errores) { Stop-ConFallo 'lint' @('Hay supresiones sin uso: pnpm exec eslint . --prune-suppressions') }
            Stop-ConFallo 'lint' $errores
        }
    }

    foreach ($prueba in (Get-ChildItem (Join-Path $movil 'scripts') -Filter 'test-*.ts' | Sort-Object Name)) {
        $r = Invoke-Paso $movil "node --no-warnings --experimental-strip-types scripts/$($prueba.Name)"
        if (-not $r.Ok) { Stop-ConFallo "pruebas ($($prueba.Name))" $r.Salida }
    }

    if ((Get-Command deno -ErrorAction SilentlyContinue) -and (Test-Path (Join-Path $Raiz 'supabase\functions'))) {
        $r = Invoke-Paso $Raiz 'deno test --no-lock --quiet --node-modules-dir=none supabase/functions'
        if (-not $r.Ok) { Stop-ConFallo 'pruebas de Edge Functions (deno)' $r.Salida }
    }

    $ganchos = Join-Path $Raiz '.claude\hooks\hooks.test.mjs'
    if (Test-Path $ganchos) {
        $r = Invoke-Paso $Raiz 'node --test .claude/hooks/hooks.test.mjs'
        if (-not $r.Ok) { Stop-ConFallo 'candados (hooks)' $r.Salida }
    }

    Write-Output 'OK'
    exit 0
} catch {
    Stop-ConFallo 'verificar.ps1' @($_.Exception.Message)
}
