# Plan de bloques

Versionado. Fecha: 2026-12-06. Repositorio publico: sin secretos, datos de usuarios ni pasos para explotar fallos abiertos.

Es la fuente de `scripts/planificar.ps1` (ver `docs/propuestas/ciclo-continuo.md`). El orden fino y las decisiones de negocio viven en `docs/PLAN_DE_TRABAJO.md` (local); aqui solo van los bloques que el ciclo puede repartir. Cada bloque dice su riesgo, sus dependencias y como se revisa en el iPhone. **Lo que no tiene trabajo seguro y pequeno lo dice, y no genera tareas de relleno.**

## Formato (lo lee el planificador)

Cada bloque empieza con `## Bxx nombre`, trae las lineas `Objetivo:`, `Riesgo:`, `Depende de:` y `Cierre:`, y una lista `Tareas:` con una tarea por linea: `- id: ... | dueno: codex|claude|emilio | delicado: no|si | alcance: ruta[, ruta] | diff: N | objetivo: ... | hecho: ...`. Una tarea que ya esta en la cola se salta. Todo lo `delicado: si` o con `dueno: emilio` se registra como «para emilio» y el ciclo no lo toma.

## B01 Accesibilidad de pantallas
Objetivo: roles y etiquetas de accesibilidad en botones y tarjetas, y objetivos tactiles con `MinTouch`.
Riesgo: bajo. Depende de: nada.
Estado: las tres tareas que quedaban (tarjeta del mapa, boton Lista, opciones de nuevo anuncio) ya estan en la cola desde antes de este plan. Una busqueda de `<Pressable` sin `accessibilityRole` no encuentra mas archivos.
Cierre: con VoiceOver activado, Mapa y Nuevo anuncio anuncian cada boton con su nombre y su rol.
Tareas:
(ninguna nueva: no hay mas trabajo seguro y pequeno verificado)

## B02 Imagenes con expo-image
Objetivo: reemplazar `Image` de `react-native` por `expo-image` (cache y carga) en las pantallas que aun lo usan.
Riesgo: bajo. Depende de: nada.
Cierre: abrir Chat con una conversacion que tenga publicacion con foto, y Editar perfil con foto: las imagenes cargan y se recortan igual que antes.
Tareas:
- id: imagen-chat-expo | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/src/screens/chat/ChatScreen.tsx | diff: 20 | objetivo: Usar Image de expo-image (contentFit cover) en la foto de la publicacion del chat | hecho: verificar.ps1 da OK y no queda Image de react-native en el archivo
- id: imagen-perfil-expo | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/src/screens/profile/EditProfileScreen.tsx | diff: 20 | objetivo: Usar Image de expo-image (contentFit cover) en la foto de perfil de Editar perfil | hecho: verificar.ps1 da OK y no queda Image de react-native en el archivo

## B03 Pruebas visuales de pantallas publicas
Objetivo: cubrir con Playwright las pantallas sin sesion que aun no tienen caso.
Riesgo: bajo. Depende de: nada. La base es produccion: los casos solo abren y miden.
Cierre: `pnpm exec playwright test --project=publico-iphone-14` pasa e incluye Restablecer contrasena.
Tareas:
- id: prueba-publica-reset | dueno: codex | delicado: no | riesgo: bajo | alcance: artrider-mobile/tests/visual/publico.spec.ts | diff: 10 | objetivo: Agregar la ruta /reset-password a la lista de pantallas publicas de publico.spec.ts | hecho: el caso abre la pantalla sin errores en consola y verificar.ps1 da OK

## B04 Tipado estricto en servicios
Objetivo: quitar los `as any` de las capas de servicios (unos 9 en `catalogService`, `messagesService`, `providerCatalogService`).
Riesgo: medio (capa de servicios: lee datos de la base). Depende de: nada.
Cierre: `verificar.ps1` sin `as any` en esos archivos y Catalogo, Chat y editar anuncio cargan igual en el iPhone.
Tareas:
- id: tipos-servicio-catalogo | dueno: claude | delicado: no | riesgo: medio | alcance: artrider-mobile/src/services/catalogService.ts | diff: 40 | objetivo: Tipar el resultado del proveedor en catalogService sin as any | hecho: verificar.ps1 OK y revision Opus LIMPIO
- id: tipos-servicio-mensajes | dueno: claude | delicado: no | riesgo: medio | alcance: artrider-mobile/src/services/messagesService.ts | diff: 40 | objetivo: Tipar publicacion y paquete en messagesService sin as any | hecho: verificar.ps1 OK y revision Opus LIMPIO

## B05 Dependencias sin uso
Objetivo: quitar de `package.json` los paquetes con cero importaciones (la lista candidata esta en `docs/CHECKLIST_CALIDAD.md`, Rendimiento 11).
Riesgo: medio (toca `package.json` y el lockfile; nunca se une solo). Depende de: nada.
Cierre: la app abre en el iPhone y `verificar.ps1` pasa. Primero comprobar cada paquete a mano: un plugin de `app.json` puede no tener importaciones y aun asi ser necesario.
Tareas:
- id: quitar-dependencias-sin-uso | dueno: claude | delicado: no | riesgo: medio | alcance: artrider-mobile/package.json, artrider-mobile/pnpm-lock.yaml | diff: 40 | objetivo: Quitar solo los paquetes comprobados como sin uso | hecho: verificar.ps1 OK y la app abre

## B06 Pago tras confirmacion y carrito
Objetivo: el Bloque A del nivel 3 y la pantalla de exito del carrito (rama `fix/carrito-pantalla-exito`).
Riesgo: alto (pagos, reservas, SQL). Depende de: decisiones de negocio de Emilio (plazo de pago, cancelacion, cargo minimo).
Cierre: reserva de punta a punta con Kushki en modo prueba, en el iPhone.
Tareas:
(ninguna para el ciclo: delicado, con plan critico y reversion; lo hacen Claude y Emilio)

## B07 Requisitos de tienda (parte de la app)
Objetivo: eliminar cuenta, reportar y bloquear, enlaces legales reales.
Riesgo: alto (auth y datos de usuarios). Depende de: B06 cerrado y decisiones de Emilio.
Cierre: lista de revision de Apple, pantalla por pantalla.
Tareas:
(ninguna para el ciclo: toca autenticacion y base de datos)

## B08 Fallos encontrados en el iPhone
Objetivo: recibir como tareas de correccion lo que Emilio encuentre al probar los bloques cerrados.
Riesgo: bajo o medio segun el fallo. Depende de: cierre de otros bloques.
Cierre: el fallo ya no se reproduce en el iPhone.
Tareas:
(ninguna hasta que Emilio reporte un fallo; entonces se agregan con `planificar.ps1 -Correccion`)

## B09 Textos centralizados
Objetivo: mover textos de pantalla a `src/constants/copy.ts`.
Riesgo: bajo. Depende de: una auditoria previa.
Estado: **sin tareas verificadas.** No se ha medido que pantallas tienen textos sueltos; inventar tareas sin esa medida seria relleno. Primero una auditoria de solo lectura (tarea de Claude), y recien despues este bloque genera fichas.
Cierre: una pantalla de ejemplo muestra los mismos textos desde `copy.ts`.
Tareas:
(ninguna hasta tener la auditoria)
