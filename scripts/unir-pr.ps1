# Única vía para unir un PR: comprueba todo, publica el informe del revisor, une con squash y borra la rama.
# Uso:  scripts/unir-pr.ps1 -Pr 22 -Informe <archivo.md>          (debe terminar en "VEREDICTO: LIMPIO")
#       scripts/unir-pr.ps1 -Pr 22 -SinRevision                    (solo si el PR toca documentación)
#       -Raiz <dir>  si la rama del PR está en un worktree
# El repositorio es PÚBLICO: el informe no debe contener secretos, datos de usuarios ni detalles explotables.
param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [string]$Informe = '',
    [switch]$SinRevision,
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Continue'
$RamasPermitidas = '^(feat|fix|chore|docs)/[\w./-]+$'
$ChecksVerdes = @('SUCCESS', 'SKIPPED', 'NEUTRAL')

function Stop-Union([string]$Motivo) { Write-Output "NO SE UNE el PR #${Pr}: $Motivo"; exit 1 }

Set-Location $Raiz
$json = gh pr view $Pr --json state,isDraft,baseRefName,headRefName,headRefOid,files,isCrossRepository
if ($LASTEXITCODE -ne 0) { Stop-Union 'no se pudo leer el PR.' }
$datos = $json | ConvertFrom-Json

if ($datos.state -ne 'OPEN') { Stop-Union "no esta abierto ($($datos.state))." }
if ($datos.isDraft) { Stop-Union 'es un borrador.' }
if ($datos.isCrossRepository) { Stop-Union 'viene de un fork.' }
if ($datos.baseRefName -cne 'develop') { Stop-Union "la base es '$($datos.baseRefName)', no develop." }
$rama = $datos.headRefName
if ($rama -notmatch $RamasPermitidas) { Stop-Union "la rama '$rama' no es feat/, fix/, chore/ ni docs/." }

$cambios = @(git status --porcelain --untracked-files=no)
$nuevos = @(git status --porcelain --untracked-files=all -- art-rider artrider-mobile supabase scripts)
if ($cambios.Count -or $nuevos.Count) { Stop-Union 'hay cambios sin commitear.' }
if ((git rev-parse HEAD) -ne $datos.headRefOid) { Stop-Union 'el checkout no coincide con la cabeza del PR (haz push o cambia de rama).' }

if ($SinRevision) {
    # Las reglas del agente y sus prompts son logica aunque sean .md.
    $conLogica = @($datos.files | Where-Object {
        $_.path -notmatch '\.md$' -or $_.path -match '(^|/)(CLAUDE|AGENTS)\.md$|(^|/)\.claude/|^docs/flujo-automatico/'
    })
    if ($conLogica.Count) { Stop-Union "-SinRevision solo vale para documentacion; hay otros archivos ($($conLogica[0].path))." }
    $comentario = 'Revisión omitida: el PR solo cambia documentación.'
} else {
    if (-not $Informe -or -not (Test-Path $Informe)) { Stop-Union 'falta el informe del revisor (-Informe).' }
    $comentario = [IO.File]::ReadAllText((Resolve-Path $Informe).Path)
    $ultima = ($comentario.Trim() -split "`n")[-1].Trim()
    if ($ultima -cne 'VEREDICTO: LIMPIO') { Stop-Union "el informe no termina en 'VEREDICTO: LIMPIO'." }
}

$verificacion = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'verificar.ps1') -Raiz $Raiz
if ($LASTEXITCODE -ne 0) { $verificacion; Stop-Union 'verificar.ps1 falla.' }

$resumen = gh pr view $Pr --json statusCheckRollup | ConvertFrom-Json
foreach ($check in @($resumen.statusCheckRollup)) {
    if (-not $check) { continue }
    $nombre = if ($check.name) { $check.name } else { $check.context }
    $estado = if ($check.state) { $check.state } elseif ($check.status -eq 'COMPLETED') { $check.conclusion } else { $check.status }
    if ($ChecksVerdes -notcontains $estado) { Stop-Union "el check '$nombre' esta en $estado." }
}

$temporal = [IO.Path]::GetTempFileName()
[IO.File]::WriteAllText($temporal, $comentario, (New-Object Text.UTF8Encoding $false))
gh pr comment $Pr --body-file $temporal | Out-Null
$comentado = ($LASTEXITCODE -eq 0)
Remove-Item $temporal -Confirm:$false
if (-not $comentado) { Stop-Union 'no se pudo publicar el informe.' }

gh pr merge $Pr --squash --match-head-commit $datos.headRefOid
if ($LASTEXITCODE -ne 0) {
    Stop-Union 'GitHub rechazo la union. Si es por proteccion de ramas, el dueño del repo debe ajustarla.'
}
Write-Output "PR #$Pr unido a develop con squash."

git push origin --delete $rama
if ($LASTEXITCODE -ne 0) { Write-Output "Aviso: no se pudo borrar la rama remota $rama." }
git fetch --quiet --prune origin
if ((git branch --show-current) -eq $rama) {
    git switch develop
    if ($LASTEXITCODE -eq 0) {
        git pull --ff-only --quiet origin develop
        git branch -D $rama
    } else { Write-Output "Aviso: no se pudo cambiar a develop; la rama local $rama sigue ahi." }
}
exit 0
