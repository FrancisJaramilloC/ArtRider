# Pasos reales del ciclo continuo (los que llaman a git, GitHub, Codex, Claude y Discord). Solo definiciones; codigo en ASCII.
# Requiere cargar antes cola-funciones, revision-funciones, bucle-funciones, plan-funciones y ciclo-funciones.
# Todos leen el contexto de $script:Ctx (lo arma scripts\ciclo-continuo.ps1): Repo, Trabajos, Cola, Scripts, Simular, Inicio, Rutas.
# Los pasos externos corren como procesos hijos: sus "exit" y su limpieza de entorno no afectan al ciclo.

function Invoke-Hijo([string]$Script, [string[]]$Argumentos) {
    $salida = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $script:Ctx.Scripts $Script) @Argumentos 2>&1 | Out-String
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}

function Get-RamaWorktree($Fila) { Join-Path $script:Ctx.Trabajos ($Fila.Rama -replace '/', '-') }
function Get-RutaFicha($Fila) { Join-Path $script:Ctx.Repo ($Fila.Tarea -replace '/', '\') }

function Send-AvisoCiclo([string]$Mensaje, [string]$Nivel) {
    $extra = if ($script:Ctx.Simular) { @('-Simular') } else { @() }
    $r = Invoke-Hijo 'avisar-discord.ps1' (@('-Mensaje', $Mensaje, '-Nivel', $Nivel) + $extra)
    if ($script:Ctx.Simular) { Write-Output $r.Salida.Trim() }
}

# Detalle de un fallo: solo en el informe local (docs\informes-locales), nunca en docs\COLA.md.
function Write-DetalleCiclo([string]$Id, [string]$Texto) {
    $ruta = Join-Path (Split-Path -Parent $script:Ctx.RutaConsumo) 'ciclo-detalle.log'
    [IO.File]::AppendAllText($ruta, "$((Get-Date).ToString('s')) $Id $Texto`n", (New-Object Text.UTF8Encoding $false))
}

# Espera sin gastar: trozos de 15 s, y sale antes si aparece PARAR o se apaga el ciclo.
function Wait-Ciclo([int]$Segundos) {
    $fin = (Get-Date).AddSeconds($Segundos)
    while ((Get-Date) -lt $fin) {
        if ((Test-Path -LiteralPath $script:Ctx.RutaParar) -or -not (Test-CicloActivo)) { return }
        Start-Sleep -Seconds ([int][Math]::Max(1, [Math]::Min(15, ($fin - (Get-Date)).TotalSeconds)))
    }
}

function Test-CicloActivo { return (Test-Path -LiteralPath $script:Ctx.RutaActivo) }

# La tarea de Codex de punta a punta, con el motor ya probado (Invoke-UnaTareaBucle). No une.
function Step-EjecutarCodex($Tarea) {
    $c = $script:Ctx
    $pasos = New-PasosCola $c.Cola $c.RutaParar 'codex' $c.Repo
    $pasos.Ficha = { param($t) Find-SecretoEnTexto ([IO.File]::ReadAllText((Get-RutaFicha $t))) }
    $pasos.Ejecutar = {
        param($t, $minutos)
        $h = Invoke-Hijo 'tarea-codex.ps1' @('-Tarea', $t.Tarea, '-Rama', $t.Rama, '-TiempoMaxMin', "$minutos")
        $registro = "$(Get-RamaWorktree $t).log"
        $cola = if (Test-Path -LiteralPath $registro) { (Get-Content -LiteralPath $registro -Tail 40 -ErrorAction SilentlyContinue) -join "`n" } else { '' }
        @{ Codigo = $h.Codigo; Salida = $h.Salida; Registro = $cola }
    }
    $pasos.Confirmar = {
        param($t)
        Invoke-CommitTarea (Get-RamaWorktree $t) (Get-TituloCommit $t.Rama ([IO.File]::ReadAllText((Get-RutaFicha $t))) $t.Id)
    }
    $pasos.Revisar = { param($t) Invoke-Hijo 'revisar-rama.ps1' @('-Rama', $t.Rama, '-Autor', 'codex', '-Raiz', (Get-RamaWorktree $t), '-Tarea', (Get-RutaFicha $t)) }
    $pasos.Publicar = { param($t) Invoke-Hijo 'publicar-rama.ps1' @('-Rama', $t.Rama, '-Raiz', (Get-RamaWorktree $t)) }
    # El motor dice "La union la haces tu" al publicar; con la union del ciclo encendida ese texto sobra.
    $pasos.Avisar = { param($m, $n) if (-not ($script:Ctx.Unir -and $m -match 'La union la haces tu')) { Send-AvisoCiclo $m $n } }
    return Invoke-UnaTareaBucle $Tarea $pasos 30
}

# Una fila que quedo "lista para revision" (limite de Claude o caida): se revisa y se publica, sin volver a ejecutar a Codex.
function Step-RetomarRevision($Fila) {
    $c = $script:Ctx
    $r = [pscustomobject]@{ Id = $Fila.Id; Tipo = 'fallo'; Estado = 'parada'; Nota = ''; Pr = '' }
    try {
        $rev = Invoke-Hijo 'revisar-rama.ps1' @('-Rama', $Fila.Rama, '-Autor', 'codex', '-Raiz', (Get-RamaWorktree $Fila), '-Tarea', (Get-RutaFicha $Fila))
        switch (Resolve-ResultadoRevision ([int]$rev.Codigo) ([string]$rev.Salida)) {
            'limpio' {
                $pub = Invoke-Hijo 'publicar-rama.ps1' @('-Rama', $Fila.Rama, '-Raiz', (Get-RamaWorktree $Fila))
                $pr = Get-NumeroPr ([string]$pub.Salida)
                if ([int]$pub.Codigo -eq 0 -and $pr) { $r.Tipo = 'pr'; $r.Estado = 'en PR'; $r.Pr = $pr; $r.Nota = "PR #$pr; revisada LIMPIO" }
                else { $r.Nota = 'la publicacion fallo; revisada y sin PR'; $r.Estado = $script:EstadosCola[2] }
            }
            'limite' { $r.Tipo = 'limite'; $r.Estado = $script:EstadosCola[2]; $r.Nota = 'limite de uso de Claude en la revision' }
            'secreto' { $r.Tipo = 'parada'; $r.Nota = 'posible secreto en el diff; ver informe local' }
            'fallo' { $r.Estado = $script:EstadosCola[2]; $r.Nota = 'la revision fallo; sin publicar' }
            default { $r.Tipo = 'bloquea'; $r.Nota = 'la revision dio BLOQUEA; ver informe local' }
        }
    } catch { $r.Nota = 'error interno al retomar la revision' }
    Set-TareaCola -Ruta $c.Cola -Id $Fila.Id -Estado $r.Estado -Notas $r.Nota
    return $r
}

# verificar.ps1 sobre la union de prueba rama + develop (sin commit); siempre se deshace. Un conflicto cuenta como rojo.
function Step-VerificarConDevelop([string]$Wt) {
    $c = $script:Ctx
    $ok = $false
    # Nada se toca si el worktree de la tarea tiene cambios: ni merge, ni abort, ni reset.
    $sucio = @(git -C $Wt status --porcelain 2>&1 | Where-Object { "$_".Trim() })
    if ($LASTEXITCODE -ne 0 -or $sucio.Count) { return $false }
    git -C $Wt merge --no-commit --no-ff origin/develop 2>&1 | Out-Null
    $fusion = ($LASTEXITCODE -eq 0)
    try {
        if ($fusion) {
            & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $c.Scripts 'verificar.ps1') -Raiz $Wt 2>&1 | Out-Null
            $ok = ($LASTEXITCODE -eq 0)
        }
    } finally {
        git -C $Wt merge --abort 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { git -C $Wt reset --merge 2>&1 | Out-Null }
    }
    return $ok
}

# Reune todo lo que Test-CondicionesUnion necesita de un PR "en PR". Nunca une.
function Step-EvaluarUnion($Fila) {
    $c = $script:Ctx
    $wt = Get-RamaWorktree $Fila
    $ctx = @{ PrCoincide = $false; VeredictoLimpio = $false; VerificarOk = $false; Dueno = $Fila.Dueno; Delicado = $Fila.Delicado; DelicadoFicha = ''; Revisor = ''; Riesgo = ''; Archivos = @(); DiffLineas = 0; LimiteDiff = 0; Secreto = $true }
    $pr = ''
    $informe = Get-RutaInforme $c.Repo $Fila.Rama
    # El PR y el informe se ligan al commit EXACTO del worktree: un PR ajeno con el mismo nombre de rama, un fork o un informe viejo no valen.
    $sha = if (Test-Path -LiteralPath $wt) { "$(git -C $wt rev-parse HEAD 2>$null)".Trim() } else { '' }
    if (Test-Path -LiteralPath $informe) {
        $textoInforme = [IO.File]::ReadAllText($informe)
        $ctx.VeredictoLimpio = [bool](Test-InformeLimpioDelCommit $textoInforme $sha)
        $ctx.Revisor = Get-RevisorInforme $textoInforme
    }
    $json = gh pr list --head $Fila.Rama --state open --json number,headRefOid,isCrossRepository,baseRefName 2>$null | ConvertFrom-Json
    $propio = Select-PrPropio $json $sha
    if ($propio) { $pr = "$($propio.number)"; $ctx.PrCoincide = $true }
    $ficha = if (Test-Path -LiteralPath (Get-RutaFicha $Fila)) { [IO.File]::ReadAllText((Get-RutaFicha $Fila)) } else { '' }
    $ctx.Alcance = @(Get-AlcanceFicha (Get-RutaFicha $Fila))
    $ctx.Riesgo = Get-CampoFicha $ficha 'Riesgo'
    $ctx.DelicadoFicha = (Get-CampoFicha $ficha 'Delicado').ToLowerInvariant()
    $ctx.LimiteDiff = Get-LimiteDiffFicha $ficha
    if ($pr -and (Test-Path -LiteralPath $wt)) {
        git -C $wt fetch --quiet origin develop 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { return @{ Pr = ''; Ctx = $ctx; Informe = $informe; Worktree = $wt } }
        $ctx.Archivos = @(git -C $wt -c core.quotepath=false diff --name-only --no-renames origin/develop...HEAD)
        $ctx.DiffLineas = Get-LineasDiff @(git -C $wt diff --numstat --no-renames origin/develop...HEAD)
        $diff = (git -C $wt diff origin/develop...HEAD) -join "`n"
        $ctx.Secreto = (@(Find-Secreto $diff).Count -gt 0) -or (@(Find-SecretoEnTexto $ficha).Count -gt 0)
        $ctx.VerificarOk = Step-VerificarConDevelop $wt
        # Si la ficha pide prueba en el telefono y el emulador esta encendido en el ciclo, se prueba la rama (2 = no se puede probar: no bloquea).
        if ($ctx.VerificarOk -and $c.ConEmulador -and (Get-CampoFicha $ficha 'Prueba en iPhone necesaria') -ceq 'si') {
            $e = Invoke-Hijo 'probar-emulador.ps1' @('-SinAvisar', '-Raiz', $wt)
            if ($e.Codigo -eq 1 -or $e.Codigo -eq 3) { $ctx.VerificarOk = $false }
        }
    }
    return @{ Pr = $pr; Ctx = $ctx; Informe = $informe; Worktree = $wt; Sha = $sha }
}

# La unica via de union es unir-pr.ps1; el cerrojo global impide que dos carriles unan a la vez.
function Step-Unir($Fila, $Info) {
    $c = $script:Ctx
    $cerrojo = New-Object Threading.Mutex($false, 'Global\ArtRider-union')
    $tomado = $false
    try {
        try { $tomado = $cerrojo.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $tomado = $true }
        if (-not $tomado) { return @{ Unido = $false; Motivo = 'otro carril esta uniendo' } }
        # Justo antes de unir se vuelve a comprobar que el PR sigue en el commit evaluado y apunta a develop.
        $vivo = gh pr view $Info.Pr --json headRefOid,baseRefName,state 2>$null | ConvertFrom-Json
        # unir-pr.ps1 exige que HEAD del worktree sea la cabeza del PR y une con --match-head-commit: aqui se exige ademas que sea el SHA evaluado.
        $headLocal = "$(git -C $Info.Worktree rev-parse HEAD 2>$null)".Trim()
        $cambio = Get-MotivoPrCambiado $vivo "$($Info.Sha)" $headLocal
        if ($cambio) { return @{ Unido = $false; Motivo = $cambio } }
        $h = Invoke-Hijo 'unir-pr.ps1' @('-Pr', $Info.Pr, '-Informe', $Info.Informe, '-Raiz', $Info.Worktree)
        $motivo = (($h.Salida -split "`r?`n") | Where-Object { $_ -match '^NO SE UNE' } | Select-Object -First 1)
        return @{ Unido = ($h.Codigo -eq 0); Motivo = "$motivo" }
    } finally { if ($tomado) { $cerrojo.ReleaseMutex() }; $cerrojo.Dispose() }
}

# develop sano: un worktree propio en origin/develop (nunca el checkout de Emilio) y verificar.ps1 completo.
function Step-DevelopSano {
    $c = $script:Ctx
    $wt = Join-Path $c.Trabajos '_ciclo-develop'
    git -C $c.Repo fetch --quiet origin develop 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $false }
    if (-not (Test-Path -LiteralPath $wt)) { git -C $c.Repo worktree add --detach $wt origin/develop 2>&1 | Out-Null }
    else { git -C $wt checkout --quiet --detach origin/develop 2>&1 | Out-Null }
    if ($LASTEXITCODE -ne 0) { return $false }
    $modulos = Join-Path $wt 'artrider-mobile\node_modules'
    if (-not (Test-Path -LiteralPath $modulos)) { cmd /c mklink /J "`"$modulos`"" "`"$(Join-Path $c.Repo 'artrider-mobile\node_modules')`"" | Out-Null }
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $c.Scripts 'verificar.ps1') -Raiz $wt 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

# Una reversion es un commit "Revert ..." en develop desde que arranco el ciclo, o el archivo docs\REVERTIDO.
function Step-HayReversion {
    $c = $script:Ctx
    if (Test-Path -LiteralPath (Join-Path $c.Repo 'docs\REVERTIDO')) { return $true }
    git -C $c.Repo fetch --quiet origin develop 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $true }
    $asuntos = @(git -C $c.Repo log origin/develop --since=$($c.Inicio.ToString('s')) --format=%s)
    return (@($asuntos | Where-Object { $_ -cmatch '^Revert\b' }).Count -gt 0)
}

# Siguiente bloque de PLAN.md aun sin filas en la cola: se planifica (planificar.ps1); un bloque sin tareas se da por visto.
function Step-Planificar($Estado) {
    $c = $script:Ctx
    $bloques = @(Read-BloquesPlan ([IO.File]::ReadAllText((Join-Path $c.Repo 'docs\PLAN.md'))))
    $filas = @(Get-Cola -Ruta $c.Cola)
    foreach ($b in $bloques) {
        if ($Estado.BloquesPlanificados -ccontains $b.Id -or @($filas | Where-Object { (Get-BloqueDeFila $_) -ceq $b.Id }).Count) { continue }
        if (-not @($b.Tareas).Count) { $Estado.BloquesPlanificados = @($Estado.BloquesPlanificados) + $b.Id; continue }
        $extra = if ($c.Simular) { @('-Simular') } else { @() }
        $h = Invoke-Hijo 'planificar.ps1' (@('-Bloque', $b.Id, '-Raiz', $c.Repo, '-Cola', $c.Cola) + $extra)
        if ($h.Codigo -eq 2) { continue }
        $Estado.BloquesPlanificados = @($Estado.BloquesPlanificados) + $b.Id
        if ($h.Codigo -ne 0) { Send-AvisoCiclo "El planificador no pudo registrar el bloque $($b.Id); se omite hasta que Emilio lo revise." 'alerta'; continue }
        if ($c.Simular) { return @{ Creadas = 0 } }
        $n = 0; $e = 0
        if ($h.Salida -match 'creadas (\d+) \| para emilio (\d+)') { $n = [int]$Matches[1]; $e = [int]$Matches[2] }
        if ($n - $e -gt 0) { return @{ Creadas = $n - $e } }
    }
    return @{ Creadas = 0 }
}

# Consumo por tarea y dueno: Codex sale del registro de la tarea; el revisor, de tokens.csv (lo escribe revisar-rama.ps1).
function Step-RegistrarConsumo($Fila, $Res, [string]$Fase) {
    $c = $script:Ctx
    $ahora = Get-Date
    $min = [Math]::Max(0, ($ahora - $c.UltimoPaso).TotalMinutes); $c.UltimoPaso = $ahora
    $registro = "$(Get-RamaWorktree $Fila).log"
    if ($Fase -ceq 'tarea' -and (Test-Path -LiteralPath $registro)) {
        Add-ConsumoCiclo $c.RutaConsumo $Fila.Id 'codex' 'tarea' (Get-TokensCodexLog ([IO.File]::ReadAllText($registro))) 0 $min $ahora
    }
    $tokens = Join-Path $c.Repo 'docs\informes-locales\tokens.csv'
    if (Test-Path -LiteralPath $tokens) {
        $ultima = @(Get-Content -LiteralPath $tokens -Tail 5) | Where-Object { $_ -match ",$([Regex]::Escape($Fila.Rama))," } | Select-Object -Last 1
        if ($ultima) {
            $p = $ultima -split ','
            if ($p.Count -ge 6) { Add-ConsumoCiclo $c.RutaConsumo $Fila.Id 'claude' 'revision' ([long]$p[4]) ([long]$p[5]) 0 $ahora }
        }
    }
}
