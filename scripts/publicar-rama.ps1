# Publica una rama lista: push, PR hacia develop e informe como comentario. NUNCA une.
# Uso:  scripts\publicar-rama.ps1 -Rama fix/x [-Raiz <carpeta de la rama>] [-Titulo "..."] [-Informe <archivo>]
#       -Simular dice lo que haria, sin escribir ni contactar GitHub.
# El repositorio es PUBLICO: no publica si el diff parece llevar un secreto.
param(
    [Parameter(Mandatory = $true)][string]$Rama,
    [string]$Raiz = '',
    [string]$Titulo = '',
    [string]$Informe = '',
    [switch]$Simular
)

$ErrorActionPreference = 'Continue'
$DirectorioScript = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Repo = Split-Path -Parent $DirectorioScript
if (-not $Raiz) { $Raiz = $Repo }
. (Join-Path $DirectorioScript 'lib\revision-funciones.ps1')
if (-not $Informe) { $Informe = Get-RutaInforme $Repo $Rama }
$Utf8 = New-Object Text.UTF8Encoding $false

function Stop-Publicacion([string]$Motivo, [int]$Codigo = 1) { Write-Output "NO SE PUBLICA ${Rama}: $Motivo"; exit $Codigo }

try { $sha = Get-ShaRama $Raiz $Rama -PermitirCambios:$Simular } catch { Stop-Publicacion $_.Exception.Message }
$texto = ''
if (Test-Path -LiteralPath $Informe) {
    $texto = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Informe).Path)
    if ($texto -notmatch "(?m)^Commit: $sha\s*$") { $texto = '' }
}
$estadoInforme = if ($texto) { "se comenta el informe ($(Get-Veredicto $texto))" } else { 'sin informe de este commit' }

if ($Simular) {
    Write-Output "SIMULACION: push de $Rama, PR hacia develop, $estadoInforme. Sin union."
    Write-Output 'No se escribio nada ni se contacto GitHub.'
    exit 0
}

git -C $Raiz fetch --quiet origin develop
if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'no se pudo hacer fetch.' }
$nuevos = git -C $Raiz rev-list --count origin/develop..HEAD
if ($LASTEXITCODE -ne 0 -or [int]"$nuevos" -lt 1) { Stop-Publicacion 'la rama no tiene commits propios.' }
# Se mira cada commit, no solo el resultado final: lo agregado y luego borrado tambien queda publicado.
$historial = [IO.Path]::GetTempFileName()
try {
    git -C $Raiz log -p --diff-merges=first-parent --no-color --no-ext-diff "--output=$historial" origin/develop..HEAD
    if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'no se pudo leer el historial de la rama.' }
    $secretos = @(Find-Secreto ([IO.File]::ReadAllText($historial)))
    # Los mensajes de commit tambien se publican.
    $mensajes = @(git -C $Raiz log --format=%B origin/develop..HEAD)
    if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'no se pudo leer los mensajes de commit.' }
    $secretos += @(Find-Secreto (($mensajes | ForEach-Object { "+$_" }) -join "`n"))
    $tocados = @(git -C $Raiz log --diff-merges=first-parent --name-only --format= origin/develop..HEAD)
    if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'no se pudo listar los archivos de la rama.' }
    $secretos += @(Find-ArchivoSensible $tocados)
} finally { [IO.File]::Delete($historial) }
if (-not $Titulo) { $Titulo = "$(git -C $Raiz log -1 --format=%s)" }
$Titulo = (ConvertTo-TextoPublico $Titulo) -replace '"', "'"
if ($secretos.Count) { Stop-Publicacion "SECRETO en el historial ($($secretos -join ', '))." 2 }

git -C $Raiz push --quiet -u origin $Rama
if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'fallo el push.' }

$temporal = [IO.Path]::GetTempFileName()
Push-Location $Raiz
try {
    $pr = "$(gh pr list --head $Rama --base develop --state open --json number --jq '.[0].number')"
    if ($LASTEXITCODE -ne 0) { Stop-Publicacion 'no se pudo consultar los PR.' }
    if (-not $pr) {
        [IO.File]::WriteAllText($temporal, "Rama publicada por scripts/publicar-rama.ps1. La union la hace Emilio.`n", $Utf8)
        $url = @(gh pr create --base develop --head $Rama --title $Titulo --body-file $temporal) | Where-Object { $_ -match '/pull/\d+' } | ForEach-Object { $_ }
        if ($LASTEXITCODE -ne 0 -or "$url" -notmatch '/pull/(\d+)') { Stop-Publicacion 'no se pudo abrir el PR.' }
        $pr = $Matches[1]
    }
    if ($texto) {
        [IO.File]::WriteAllText($temporal, (ConvertTo-TextoPublico $texto), $Utf8)
        gh pr comment $pr --body-file $temporal | Out-Null
        if ($LASTEXITCODE -ne 0) { Stop-Publicacion "el PR #$pr quedo abierto, pero no se pudo comentar el informe." }
    }
} finally {
    Pop-Location
    [IO.File]::Delete($temporal)
}
Write-Output "PR: $pr"
Write-Output "PUBLICADA $Rama en el PR #$pr hacia develop; $estadoInforme. Sin union."
exit 0
