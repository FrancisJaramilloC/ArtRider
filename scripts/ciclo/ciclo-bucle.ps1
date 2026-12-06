# Bucle del ciclo continuo. Solo definiciones; codigo en ASCII. Requiere cola-funciones, revision-funciones, plan-funciones y ciclo-funciones.
# El bucle no sabe lanzar nada: recibe los pasos ($S) como bloques de codigo, igual que bucle-funciones.ps1. Asi las decisiones
# (paradas, topes, limites de uso, orden de trabajo) se prueban sin modelos, sin GitHub y sin Discord.
# $P (parametros): RutaEstado, Unir, MaxUnidosDia, MaxUnidosCorrida, MaxFallosSeguidos, MaxMinutos (0 = sin limite),
#   MaxTareas (0 = sin limite), EsperaSinTrabajoSeg, MaxListasRevision, Capas.
# $S (pasos): Ahora, Dormir, Parar, Activo, Filas, Tomar, Ejecutar, Retomar, EvaluarUnion, Unir, DevelopSano, HayReversion,
#   Actualizar, Planificar (recibe el estado), Avisar, Consumo, Latido, LeerLatido, ProcesoVivo.
# Devuelve @{ Codigo; Motivo; Resultados; Unidos }. Codigo: 0 normal | 2 parada de seguridad | 3 limite de uso al salir.

function Set-Parada($Estado, $S, [string]$Motivo, [string]$Mensaje) {
    $Estado.Parada = $Motivo
    try { & $S.Avisar $Mensaje 'parada' | Out-Null } catch { }
}

# Un limite de uso: el dueno que se agoto espera 30, 60, 120 o 300 minutos; el otro sigue con lo suyo.
function Register-LimiteUso($Estado, $S, [string]$Dueno, [datetime]$Ahora, [string]$Id) {
    if ($Dueno -ceq 'claude') {
        $Estado.FallosLimiteClaude = [int]$Estado.FallosLimiteClaude + 1
        $min = Get-EsperaLimiteMin $Estado.FallosLimiteClaude
        $Estado.ReanudarClaude = $Ahora.AddMinutes($min).ToString('s')
    } else {
        $Estado.FallosLimiteCodex = [int]$Estado.FallosLimiteCodex + 1
        $min = Get-EsperaLimiteMin $Estado.FallosLimiteCodex
        $Estado.ReanudarCodex = $Ahora.AddMinutes($min).ToString('s')
    }
    try { & $S.Avisar "Limite de uso de $Dueno (tarea $Id). Se reanuda en $min min; el otro carril sigue." 'alerta' | Out-Null } catch { }
}

# Avisa (una vez) el cierre de cada bloque nuevo: Emilio lo revisa en el iPhone mientras el ciclo sigue con otros.
function Send-CierresDeBloque($Estado, $S, $Filas) {
    $bloques = @($Filas | ForEach-Object { Get-BloqueDeFila $_ } | Where-Object { $_ } | Select-Object -Unique)
    foreach ($b in $bloques) {
        if ($Estado.BloquesAnunciados -ccontains $b -or -not (Test-BloqueCerrado $Filas $b)) { continue }
        $Estado.BloquesAnunciados = @($Estado.BloquesAnunciados) + $b
        try { & $S.Avisar "Bloque $b cerrado: todas sus tareas estan unidas a develop. Listo para probar en el iPhone; el ciclo sigue con otros bloques." 'info' | Out-Null } catch { }
    }
}

# Intenta unir una fila "en PR". Devuelve 'unida' | 'no-unible' | 'fallo' | 'parada'. Nunca lanza.
function Invoke-IntentoUnion($P, $S, $Estado, $Fila, $Run) {
    try {
        $info = & $S.EvaluarUnion $Fila
        $ctx = $info.Ctx
        $ctx.Unir = [bool]$P.Unir; $ctx.Parar = [bool](& $S.Parar); $ctx.DevelopSano = [bool]$Run.Sano
        $ctx.UnidosHoy = $Estado.UnidosHoy; $ctx.MaxUnidosDia = $P.MaxUnidosDia
        $ctx.UnidosCorrida = $Run.Unidos; $ctx.MaxUnidosCorrida = $P.MaxUnidosCorrida; $ctx.Capas = $P.Capas
        $cond = Test-CondicionesUnion ([pscustomobject]$ctx)
        if (-not $cond.Ok) {
            & $S.Actualizar $Fila.Id 'en PR' ('no se une solo: ' + (($cond.Motivos | Select-Object -First 2) -join '; ')) | Out-Null
            return 'no-unible'
        }
        $u = & $S.Unir $Fila $info
        if (-not $u.Unido) {
            & $S.Actualizar $Fila.Id 'en PR' 'union fallida, ver informe local' | Out-Null
            if ($S.ContainsKey('Detalle')) { try { & $S.Detalle $Fila.Id "la union fallo: $($u.Motivo)" } catch { } }
            return 'fallo'
        }
        $Estado.UnidosHoy = [int]$Estado.UnidosHoy + 1; $Run.Unidos++
        $Estado.FallosSeguidos = 0
        & $S.Actualizar $Fila.Id 'hecha' "unida a develop (PR #$($info.Pr)) por el ciclo" | Out-Null
        $Run.Sano = [bool](& $S.DevelopSano)
        if ($Run.Sano) { $Estado.UltimoDevelopSano = (& $S.Ahora).ToString('s') }
        if (-not $Run.Sano) { Set-Parada $Estado $S 'develop en rojo tras una union' "develop quedo en rojo tras unir $($Fila.Id). El ciclo se detiene."; return 'parada' }
        if (& $S.HayReversion) { Set-Parada $Estado $S 'hay una reversion en develop' 'Se detecto una reversion en develop. El ciclo se detiene.'; return 'parada' }
        Send-CierresDeBloque $Estado $S @(& $S.Filas)
        return 'unida'
    } catch {
        $detalleError = $_.Exception.Message
        try { & $S.Actualizar $Fila.Id 'en PR' 'union fallida, ver informe local' | Out-Null } catch { }
        if ($S.ContainsKey('Detalle')) { try { & $S.Detalle $Fila.Id "error interno al unir: $detalleError" } catch { } }
        return 'fallo'
    }
}

# Resultado de una tarea ejecutada o retomada: actualiza contadores y estado. Devuelve 'seguir' | 'parada'.
function Set-ResultadoTarea($P, $S, $Estado, $Res, [datetime]$Ahora) {
    switch ($Res.Tipo) {
        'limite' {
            $dueno = if ("$($Res.Nota)" -match 'Claude') { 'claude' } else { 'codex' }
            Register-LimiteUso $Estado $S $dueno $Ahora $Res.Id
        }
        'parada' { Set-Parada $Estado $S "tarea $($Res.Id) rechazada, fuera de alcance o con un posible secreto" "Tarea $($Res.Id): rechazada, fuera de alcance o con un posible secreto. El ciclo se detiene."; return 'parada' }
        'pr' { $Estado.FallosSeguidos = 0; $Estado.FallosLimiteCodex = 0; $Estado.FallosLimiteClaude = 0 }
        default {
            $Estado.FallosSeguidos = [int]$Estado.FallosSeguidos + 1
            if ($Estado.FallosSeguidos -ge $P.MaxFallosSeguidos) {
                Set-Parada $Estado $S "$($P.MaxFallosSeguidos) fallos seguidos" "$($P.MaxFallosSeguidos) fallos seguidos (ultimo: tarea $($Res.Id)). El ciclo se detiene."
                return 'parada'
            }
        }
    }
    return 'seguir'
}

# Segundos hasta la proxima hora de reanudacion (minimo 60), o la espera por falta de trabajo.
function Get-EsperaSeg($Estado, [datetime]$Ahora, [int]$PorDefecto) {
    $fechas = @()
    foreach ($r in @($Estado.ReanudarCodex, $Estado.ReanudarClaude)) {
        $h = [datetime]::MinValue
        if ($r -and [datetime]::TryParse($r, [ref]$h) -and $h -gt $Ahora) { $fechas += $h }
    }
    if (-not $fechas.Count) { return $PorDefecto }
    $min = ($fechas | Sort-Object | Select-Object -First 1)
    return [int][Math]::Max(60, [Math]::Min(($min - $Ahora).TotalSeconds, 3600))
}

function Invoke-CicloContinuo($P, $S) {
    $estado = Read-EstadoCiclo $P.RutaEstado
    $inicio = & $S.Ahora
    $run = @{ Sano = $null; Unidos = 0 }
    $listaRev = $script:EstadosCola[2]
    $resultados = @(); $saltadas = @(); $retomadas = @(); $tareas = 0; $motivo = ''; $avisoSinTrabajo = $false
    # Reanudacion segura: lo que quedo "en curso" sin un ciclo vivo no se reintenta; queda parado y se avisa.
    # El latido que cuenta es el del ciclo ANTERIOR: uno escrito por este mismo proceso no prueba que haya otro ciclo vivo.
    $latidoPrevio = & $S.LeerLatido
    if ($latidoPrevio -and [int]$latidoPrevio.Pid -eq [int]$P.PidPropio) { $latidoPrevio = $null }
    foreach ($h in @(Find-FilasHuerfanas @(& $S.Filas) $latidoPrevio $inicio $S.ProcesoVivo)) {
        & $S.Actualizar $h.Id 'parada' 'quedo en curso sin un ciclo vivo (reinicio o suspension); revisar su worktree' | Out-Null
        try { & $S.Avisar "Tarea $($h.Id) quedo en curso sin un ciclo vivo (reinicio o suspension). Queda parada; revisa su worktree." 'alerta' | Out-Null } catch { }
    }
    while ($true) {
        $ahora = & $S.Ahora
        if (& $S.Parar) { $motivo = 'interruptor PARAR'; break }
        if (-not (& $S.Activo)) { $motivo = 'el ciclo se desactivo'; break }
        if ($estado.Parada) { $motivo = "parada: $($estado.Parada)"; break }
        if ($P.MaxMinutos -gt 0 -and ($ahora - $inicio).TotalMinutes -ge $P.MaxMinutos) { $motivo = 'tiempo maximo de la corrida'; break }
        if ($P.MaxTareas -gt 0 -and $tareas -ge $P.MaxTareas) { $motivo = 'maximo de tareas de la corrida'; break }
        Update-ContadorDia $estado $ahora
        Save-EstadoCiclo $P.RutaEstado $estado
        $filas = @(& $S.Filas)
        $codexEnLimite = Test-SigueEnLimite $estado.ReanudarCodex $ahora
        $claudeEnLimite = Test-SigueEnLimite $estado.ReanudarClaude $ahora
        if ($null -eq $run.Sano) { $run.Sano = [bool](& $S.DevelopSano) }

        # A. Una union pendiente (PR ya revisado LIMPIO), de uno en uno.
        $hechoAlgo = $false
        $candidata = $filas | Where-Object { $_.Estado -ceq 'en PR' -and $_.Dueno -ceq 'codex' -and $saltadas -cnotcontains $_.Id } | Select-Object -First 1
        if ($candidata) {
            if ($estado.UnidosHoy -lt $P.MaxUnidosDia -and $run.Unidos -lt $P.MaxUnidosCorrida -and $P.Unir) {
                # develop se revalida antes de unir si la ultima comprobacion tiene mas de 15 minutos (puede romperse por otra via).
                $vista = [datetime]::MinValue
                if (-not $estado.UltimoDevelopSano -or -not [datetime]::TryParse("$($estado.UltimoDevelopSano)", [ref]$vista) -or ($ahora - $vista).TotalMinutes -gt 15) {
                    $run.Sano = [bool](& $S.DevelopSano)
                    if ($run.Sano) { $estado.UltimoDevelopSano = $ahora.ToString('s') }
                }
                $r = Invoke-IntentoUnion $P $S $estado $candidata $run
                if ($r -cne 'unida') { $saltadas += $candidata.Id }
                if ($r -ceq 'fallo') {
                    $estado.FallosSeguidos = [int]$estado.FallosSeguidos + 1
                    if ($estado.FallosSeguidos -ge $P.MaxFallosSeguidos) { Set-Parada $estado $S "$($P.MaxFallosSeguidos) fallos seguidos" "$($P.MaxFallosSeguidos) fallos seguidos (ultimo: la union de $($candidata.Id)). El ciclo se detiene." }
                }
                if ($r -ceq 'parada') { Save-EstadoCiclo $P.RutaEstado $estado; continue }
                $hechoAlgo = $true
            } elseif (-not $P.Unir) { $saltadas += $candidata.Id }
        }
        if (-not $hechoAlgo -and -not $claudeEnLimite) {
            # B. Retomar una revision que quedo a medias por un limite de Claude o por una caida.
            $lista = $filas | Where-Object { $_.Estado -ceq $listaRev -and $_.Dueno -ceq 'codex' -and $_.Delicado -ceq 'no' -and $retomadas -cnotcontains $_.Id } | Select-Object -First 1
            if ($lista) {
                $retomadas += $lista.Id
                $res = & $S.Retomar $lista
                $resultados += $res
                & $S.Consumo $lista $res 'revision'
                if ((Set-ResultadoTarea $P $S $estado $res $ahora) -ceq 'parada') { Save-EstadoCiclo $P.RutaEstado $estado; continue }
                $hechoAlgo = $true
            }
        }
        if (-not $hechoAlgo -and -not $codexEnLimite) {
            # C. Una tarea nueva. Si lo producido no puede salir (Claude agotado, union apagada o con tope), Codex produce solo
            # hasta MaxListasRevision tareas pendientes de revisar o de unir y espera: nada se une sin revision.
            $salidaCerrada = ($claudeEnLimite -or -not $P.Unir -or $estado.UnidosHoy -ge $P.MaxUnidosDia -or $run.Unidos -ge $P.MaxUnidosCorrida)
            $esperandoRevision = @($filas | Where-Object { $_.Estado -ceq $listaRev -or $_.Estado -ceq 'en PR' }).Count
            if (-not ($salidaCerrada -and $esperandoRevision -ge $P.MaxListasRevision)) {
                $excluir = @(Get-IdsNoElegibles $filas $P.RaizFichas)
                $tarea = & $S.Tomar $excluir
                if ($tarea) {
                    $avisoSinTrabajo = $false; $tareas++
                    & $S.Latido $tarea.Id 'ejecutar'
                    $res = & $S.Ejecutar $tarea
                    $resultados += $res
                    & $S.Consumo $tarea $res 'tarea'
                    if ((Set-ResultadoTarea $P $S $estado $res $ahora) -ceq 'parada') { Save-EstadoCiclo $P.RutaEstado $estado; continue }
                    $hechoAlgo = $true
                } else {
                    # D. Sin tarea: el planificador convierte el siguiente bloque en fichas; si no hay, se espera sin gastar.
                    $plan = & $S.Planificar $estado
                    if ($plan -and $plan.Creadas -gt 0) { $hechoAlgo = $true }
                }
            }
        }
        Save-EstadoCiclo $P.RutaEstado $estado
        if ($hechoAlgo) { continue }
        # Nada que hacer ahora: esperar (limite de uso o sin trabajo) sin llamar a ningun modelo.
        if (-not $avisoSinTrabajo) {
            $avisoSinTrabajo = $true
            $razon = if ($codexEnLimite -or $claudeEnLimite) { 'esperando que se renueve un limite de uso' } else { 'sin trabajo disponible en la cola ni bloques por planificar' }
            try { & $S.Avisar "Ciclo en espera: $razon." 'info' | Out-Null } catch { }
        }
        & $S.Latido '' 'espera'
        & $S.Dormir (Get-EsperaSeg $estado $ahora $P.EsperaSinTrabajoSeg)
    }
    Save-EstadoCiclo $P.RutaEstado $estado
    $codigo = if ($estado.Parada) { 2 } else { 0 }
    return @{ Codigo = $codigo; Motivo = $motivo; Resultados = $resultados; Unidos = $run.Unidos }
}
