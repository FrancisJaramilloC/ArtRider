\# ArtRider · Contexto compacto (actualizado 2026-11-24)



> Úsalo como fuente de verdad. No re-explores lo que está aquí. Si algo cambia, actualiza SOLO la sección afectada y la fecha. Idioma: español.



\## 1. Qué es

Marketplace P2P de renta de equipos profesionales para eventos (audio, iluminación, video, producción), estilo Airbnb: ArtRider es la plataforma y cobra comisión; el Partner presta el servicio completo (entrega, instala, monitorea, retira). Los \*\*paquetes\*\* (combos armados) son el producto principal. Empieza en \*\*Loja, Ecuador\*\*; el plan es replicar ciudad por ciudad (otras ciudades de Ecuador y luego otros países). Lanzamiento objetivo: ene–feb 2027.

\- Empresa: ArtRider S.A.S. (constituida 29-jun-2026, RIMPE, cuenta en Banco de Loja). Socios: Emilio Peña (Gerente General, dev principal), Jean Carlos Cuenca, Francisco "Pancho" Jaramillo.

\- Dominio artrider.ec (sin sitio aún; Resend/SMTP para correos de Auth pendiente).

\- Problema que resuelve: organizar un evento hoy es cotizar por WhatsApp, sin precios claros, sin disponibilidad ni protección de pago; el dueño de equipos depende del boca a boca. Además, el 90 % de la gente no sabe qué equipo necesita (de ahí el Advisory).



\## 2. Vocabulario (solo texto de UI; la base y el código no cambian)

\- \*\*Rider\*\* = quien alquila (código: client). \*\*Partner\*\* = quien ofrece equipos (código: provider/providers). La web aún dice Cliente/Proveedor.



\## 3. Reglas de negocio decididas

\- \*\*Reserva por solicitud\*\* (Airbnb): el Rider elige fecha/hora del evento; el Partner acepta o rechaza. Sin bloqueo automático de fechas (eventos de tarde/noche, desmontaje esa noche). El tiempo de instalación es informativo.

\- \*\*Precios en centavos.\*\* El Partner fija lo que quiere ganar (ej. $80). ArtRider suma 15 % de comisión (Rider ve $92) y 5 % de tarifa de servicio sobre ese subtotal ($96.60); redondeo "charm" a .99 solo sobre el total final. Comisión y tarifa se guardan por separado (config, no hardcodeado). El Rider nunca ve la comisión ni lo que gana el Partner.

\- \*\*Pago al Partner:\*\* 24 h después de terminada la reserva, si no hay problema. Mientras tanto "Por cobrar"; "Cobrado" solo tras registrar el pago. ArtRider retiene el dinero. Impuestos por definir con contador.

\- \*\*Antes del pago\*\* Rider y Partner no ven datos del otro; el teléfono del Partner se revela al Rider una vez ACTIVE/PAID/COMPLETED. Toda comunicación previa dentro del chat (protege la comisión).

\- \*\*Carrito:\*\* cada ítem es su propia reserva con su fecha, agrupadas por `orders`/`order\_id`; se paga con un solo ticket Kushki. Rechazar/cancelar un ítem = reembolso parcial.

\- Facturación SRI manual por ahora. Reseñas en ambos sentidos (Rider↔Partner) planeadas. Anti-bypass y fondo de protección (RiderCovery/FRA) en el diseño de negocio.



\## 4. Stack y repos

\- Repo: `C:\\Users\\emili\\Desktop\\ArtRider` (remoto github.com/FrancisJaramilloC/ArtRider, \*\*privado\*\*). Carpetas: `art-rider/` (web Next.js, hoy fuera de uso y por rehacer), `artrider-mobile/` (Expo SDK 58, activa, pruebas en iPhone), `supabase/` (funciones y SQL).

\- Móvil: React Native + Expo Router, TypeScript estricto, expo-secure-store, react-native-maps, Kushki vía WebView oculto con kushki.min.js. Habla directo con Supabase (mismo esquema/RLS), sin capa REST.

\- Backend: Supabase (proyecto `rgjsjesjvxcybprtmhrc`, \*\*producción, plan Free, sin backups, no hay proyecto de desarrollo\*\*). Se prueba contra producción: cuidado extremo.

\- Edge Functions: `kushki-charge`, `client-cancel-booking`, `provider-respond-booking`, `upload-listing-cover`; helper `\_shared/keys.ts` (`getServiceKey()`, `getPublishableKey()`).

\- Pagos: Kushki en \*\*UAT\*\* (sin credenciales de producción aún).

\- \*\*pnpm siempre\*\* (nunca npm/npx/yarn; solo `pnpm-lock.yaml`). uv para Python.

\- RPCs clave: create\_booking, create\_package\_booking, create\_cart\_order, get\_cart\_total, get\_client\_bookings, get\_client\_order\_detail, get\_provider\_bookings, provider\_set\_booking\_status, provider\_finalize\_booking, get\_my\_conversations, get\_listing\_reviews, get\_package\_reviews, get\_unavailable\_dates.



\## 5. Estado del móvil (MVP casi completo)

Hecho y probado en dispositivo: auth + recuperación de contraseña, Home con búsqueda/filtros inline (4 tabs: Home/Reservas/Mensajes/Perfil), detalle de equipo y paquete, reseñas, mapa, favoritos, mensajería en tiempo real (borrador hasta el primer mensaje, archivar/eliminar), carrito y checkout Kushki, Mis Reservas con grupos y detalle de pedido, modo Partner (Hoy, Anuncios con wizard de equipos y paquetes + edición + vista previa, Calendario real, aceptar/rechazar, reseñas, perfil).

Por probar en iPhone: detalle del pedido, pantalla "Solicitudes enviadas", wizard de paquete completo, Ganancias.



\## 6. Flujo de trabajo (obligatorio)

\- Solo \*\*main\*\* (intocable; tiene 2 commits extra a propósito, no tocar) y \*\*develop\*\* son permanentes. Una rama por bloque de trabajo, siempre cortada de develop actualizada; cuando funciona y no rompe nada se mezcla a develop, se pushea y se borra (`git branch -d`, nunca `-D`, `--force` ni `reset --hard`). Nunca trabajar directo en develop. Nunca `git add -A` desde la raíz.

\- `gh` no está instalado: las mezclas se hacen con merge local `--no-ff` y push, o PR manual con base \*\*develop\*\*.

\- Tras cambiar de rama: `pnpm expo start -c`. No cambiar de rama mientras se prueba.

\- Despliegue de funciones: `pnpm dlx supabase functions deploy <fn> --no-verify-jwt --use-api --project-ref rgjsjesjvxcybprtmhrc`, \*\*desde develop actualizada\*\*, una por vez, probando cada una.

\- SQL: revisar antes de que se ejecute. Bloques con BEGIN/COMMIT. `NOTIFY pgrst, 'reload schema';` si el RPC no aparece. Funciones SECURITY DEFINER con `SET search\_path = public` y EXECUTE solo a `authenticated`. No ejecutar nunca scripts de "deshacer" salvo emergencia.

\- Preferencias de Emilio: archivos completos en vez de diffs parciales; prompts listos para pegar en Claude Code; para tareas grandes, prompt sin commit → revisar → probar → push.



\## 7. Seguridad: estado

\*\*Hecho:\*\* C1 (reservas solo desde servidor, ya en develop); revocados TRUNCATE/TRIGGER/REFERENCES a anon/authenticated; funciones personales cerradas a anon; search\_path fijado; ramas limpias.

\*\*En curso: rotación de llaves Supabase\*\* (había `service\_role` en el historial de Git). Llaves nuevas creadas. Desplegadas y OK: `upload-listing-cover`. Desplegada: `provider-respond-booking` (ver incidencia abajo). Faltan: `client-cancel-booking` y `kushki-charge` (al final). Luego: Vercel, `.env` móvil con publishable key + build nuevo, desactivar llaves legacy y revocar el secreto JWT legacy. Revisar a mano el historial de `artrider-mobile/.env` (versionado 17–22 oct) y reportar solo nombres de variables. Verify JWT debe estar apagado en las funciones con llaves nuevas.

\*\*Pendiente:\*\* C2 (web crea reservas sin pasar por el servidor; \*\*no comprar desde la web\*\*); REQUIRE\_EXPECTED\_TOTAL=true en kushki-charge; lista blanca de tipos y límites de bucket en subidas; `debug\_check\_provider` (cerrar/borrar tras confirmar que nadie la usa); clasificar 14 funciones SECURITY DEFINER ejecutables por anon; revisar RLS y permisos de escritura tabla por tabla; rate limit; CORS y cabeceras (web); quitar `exp://\*\*` y localhost de Redirect URLs; proyecto Supabase de desarrollo; plan de backups (Pro o dump); limpiar cuentas de prueba; escaneo de secretos (gitleaks); pnpm audit.

\*\*Incidencia abierta:\*\* al rechazar una reserva de un carrito, Kushki respondió "Solo se permite un reembolso parcial por transacción" (500); el segundo intento "funcionó". Hay que confirmar si el Rider recibió realmente el reembolso. Monto reembolsado ($6.04) sin verificar contra Kushki. No pasar a producción hasta resolverlo (probable diseño: reembolso total/anulación o una transacción por ítem).

\*\*Hallazgos 2026-11-24 (verificados en solo lectura; detalle en Notion "Backlog crítico", H1–H5):\*\*

\- H1: `provider\_finalize\_booking` pasa ACTIVE/PAID → COMPLETED \*\*sin validar fechas\*\* (causa del bug QA #36). COMPLETED sí es alcanzable.

\- H2: un ticket por carrito + Kushki permite un solo reembolso parcial por transacción ⇒ el segundo ítem rechazado/cancelado de un mismo pedido no se puede reembolsar. Pedido del incidente: `41b0ba1f` (20-nov, $174.99; ítems $48.27 pendiente, $120.68 activa, $6.04 cancelada). La base no registra reembolsos; verificar en la consola de Kushki UAT. Logs del 20-nov ya no existen (plan Free). `provider-respond-booking`: UPDATE no condicional al estado y sin timeout hacia Kushki.

\- H3: `client-cancel-booking` (v1 desplegada) tiene el mismo límite y usa `SUPABASE\_ANON\_KEY`/`SUPABASE\_SERVICE\_ROLE\_KEY` directo (se rompe al apagar legacy). No desplegar hasta revisarlo.

\- H4 (resuelto): los 19 bugs QA "Arreglado por probar" de `feat/ui-redesign` ya están en develop (commit 3443476 en origin/develop; rama borrada). Solo falta probarlos en el iPhone.

\- Kushki UAT: el 24-nov Emilio no pudo entrar a la consola (posible cuenta desactivada). Último cobro en la base: 20-nov. Mientras no se recupere, no se puede verificar el reembolso de $6.04 ni probar cobros/reembolsos.



\## 8. Pendientes por área (orden de prioridad)

1\. Terminar rotación de llaves + incidencia de reembolsos.

2\. Bloqueos para tiendas: URLs reales de privacidad y términos, eliminar cuenta, reportar/bloquear contenido, datos de contacto/soporte, checkbox y versión de términos, política de reembolsos coherente (la web dice 48 h gratis, el móvil otra cosa).

3\. Dinero: cotización Kushki (comisión, mínimo mensual, contracargos, split), UAT→producción, margen real (\~3,5 %), IVA sobre comisión con contador, KYC de Partners.

4\. Producto: expiración de solicitud 24 h y motivo de rechazo, autorizar/capturar en vez de cobrar y reembolsar, notificaciones, galería multi-foto, "Finalizar reserva" (existe `provider\_finalize\_booking`, pero sin validar fechas: ver §7 H1; habilita reseñas bidireccionales y borrar conversación), Apple/Google sign-in, dominio + Resend.

5\. Calidad: Checklist de 95 puntos en Notion (rendimiento 38, seguridad 26, legal 28, accesibilidad 3). Vista "Plan por fases" agrupada por la fórmula `Fase` (1 Tiendas y legal, 2 Seguridad, 3 Rendimiento móvil, 4 Accesibilidad, 5 Solo web, 6 Después); la propiedad `Fase manual` manda sobre la fórmula cuando la regla se equivoca. Ramas sugeridas: fix/seguridad-secretos, fix/pagos-produccion, fix/seguridad-subidas, fix/seguridad-bookings-web, docs/legal-tiendas, perf/rendimiento-listas, perf/imagenes, a11y/accesibilidad, chore/observabilidad, chore/dependencias.

6\. Web: rehacer con el nivel del móvil y alinear precios/pagos (C2); ESLint (91 errores); versionar en el repo las definiciones de RPC/tablas (cart\_items no está en el repo). Al llegar a main: manejar el "revert del PR #13" (revert-the-revert) con cuidado.



\## 9. ArtRider Advisory (recomendador)

\- Objetivo: que la gente que no sabe qué necesita reciba 3 paquetes recomendados (Básico/Recomendado/Completo) a partir de un wizard corto, usando metadatos de equipos y paquetes. Primero reglas y puntajes, luego ML cuando haya datos. El LLM solo interpreta texto libre y redacta la explicación.

\- Reglas en Notion (base "ArtRider Advisory" + página knowledge-base): ADV-001 tipos de evento (base score, factores de audio y luces), ADV-002 lugares (interior/exterior; exterior ⇒ respaldo de energía), ADV-003 actividades (impacto en audio/luces/escenario, multi-selección), ADV-004 puntaje por invitados, ADV-005 ECS = base + lugar + invitados + impactos (LOW ≤80, MEDIUM ≤160, HIGH ≤260, VERY\_HIGH), ADV-005b audio\_raw y lighting\_raw, ADV-005c escenario, ADV-005d \*\*PTR\*\* (perfil técnico: complejidad, audio, luces, escenario, respaldo, presupuesto), ADV-006 dataset de feedback (el activo más valioso, anonimizado), ADV-007 correcciones del experto (Daniel) como etiquetas.

\- Plan de motor: wizard → PTR → filtros duros (fecha, capacidad, exterior⇒energía, presupuesto) → puntaje de ajuste (castigo mayor por quedarse corto que por sobredimensionar; precio, calificación, cercanía) → 3 paquetes con razón. Metadatos nuevos necesarios en paquetes/equipos: niveles de audio/luces/escenario, rango de personas, interior/exterior, tipos de evento, y especificaciones por equipo (vatios, lúmenes) para calcular la capacidad del paquete sumando ítems.

\- Guardar desde el día 1 cada sesión (respuestas, PTR, paquetes mostrados con puntaje, clic, reserva, precio final, calificación posterior). Fases ML: reglas → calibrar pesos (regresión logística/ranking) → gradient boosting sobre correcciones y probabilidad de reserva → filtrado colaborativo con volumen.

\- \*\*Decisión pendiente:\*\* el Notion describe envío a 3 proveedores, reloj de 2 h y "el primero en responder gana"; el MVP propuesto es recomendar paquetes del catálogo al instante y dejar ese flujo para después. Varias tareas GC-001 a GC-007 figuran "Listo" en Notion, sin código visto en el móvil: confirmar. Rama prevista: `feat/advisory-motor`.



\## 10. Notion (dónde está cada cosa)

\- Home: "ArtRider - Workspace Principal" (reordenada 2026-11-20): Requisitos Web/Mobile, Lanzamiento, Backlogs (Mobile, Errores Mobile, Errores Web, Desarrollo), Documentación, Advisory, Gestión, Diseño.

\- Privada: "Backlog crítico · ArtRider" (pendientes, decisiones; arriba los hallazgos H1–H5 del 2026-11-24) y dentro la base "Checklist de calidad · ArtRider" (95 puntos con estado, prioridad, rama sugerida, evidencia y fase).

\- Otras: "Especificación · Reserva por solicitud", "Bugs QA · ArtRider Mobile", Kit de Marca.



\## 11. Herramientas de Claude Code

\- Plugin ECC instalado (alcance usuario, hooks mínimos) para revisión de código y planificación. Decisión 2026-11-18: instalar agent-skills (sin cablear hooks) y graphify (por proyecto, con `.graphifyignore`, primera corrida `--code-only`). NO instalar OmniRoute ni ponytail.

\- Para ahorrar tokens: leer solo los archivos necesarios, no re-explorar el repo, usar este documento y graphify, y mantener las sesiones por rama/bloque.

\- Permitido sin preguntar en Claude Code: git status/log/diff/branch/fetch, ls, grep, pnpm tsc/test/lint. Piden confirmación: git push/merge/reset/rebase, rm, supabase functions deploy, SQL y todo lo que toque .env o claves.

\- Conector de Supabase en el chat: \*\*solo lectura\*\*, limitado a `rgjsjesjvxcybprtmhrc`. Nunca escrituras ni cambios de esquema desde el conector: el SQL de escritura se entrega para el SQL Editor.



\## 11b. Modelos y flujo de planes

\- \*\*Sin Fable\*\* (Emilio no tiene créditos y no va a comprar): solo Opus 5.5 y Sonnet 5.5.

\- \*\*Planes grandes:\*\* Opus (arquitectura, seguridad de pagos, Advisory, lanzamiento, decisiones difíciles). Los planes se escriben en archivo (`docs/PLAN\_<tema>.md` o página en Notion) con pasos, archivos a tocar, criterios de "terminado", riesgos y prueba en iPhone.

\- \*\*Programar en Claude Code:\*\* Opus para todo lo que toque dinero, permisos, SQL o varias carpetas (esfuerzo Alto por defecto; Medio para implementar un plan ya escrito). Sonnet para lo mecánico y de lectura (diagnósticos, grep, documentación, arreglos de una línea, limpieza de ramas, revisión de diffs). Se cambia con `/model` en Claude Code. Al dar un prompt para Claude Code, indicar qué modelo usar.

\- \*\*Chat normal:\*\* Sonnet para el trabajo diario (prompts, revisar SQL, QA, Notion, balance de estado); Opus solo para planes grandes.

\- Para gastar menos Opus: planear solo los bloques grandes y guardar cada plan en archivo; Sonnet revisa los diffs de Opus; el contexto compacto acorta las sesiones.

\- Un plan por bloque de trabajo y una rama por plan; Claude Code implementa desde el archivo del plan, no desde la conversación.

\- Revisión cruzada: quien escribe el código no lo revisa; otro modelo revisa el diff antes de mezclar a develop (sobre todo SQL, pagos y permisos).

\- Las pruebas en iPhone las hace Emilio; nada se despliega a producción sin su confirmación paso a paso.

\- Al dar comandos o prompts: indicar siempre dónde ejecutarlos (PowerShell en el repo, SQL Editor de Supabase, terminal de Claude Code o Notion), cómo entrar ahí, el prompt en bloque de código y qué resultado pegar de vuelta.



\## 12. Marketing

Videos cortos (30 s): gancho en la primera frase, explicación simple, cierre con pregunta para comentarios. Mensaje central: "casi nadie sabe qué equipo necesita" → paquetes por número de personas. No prometer "garantizado"; sí es verdad: pago dentro de la app y reembolso si el Partner rechaza.

