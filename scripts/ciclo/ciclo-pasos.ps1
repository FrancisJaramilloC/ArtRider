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
    $pasos.Avisar = { param($m, $n) Send-AvisoCiclo $m $n }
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
