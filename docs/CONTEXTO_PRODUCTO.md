# ArtRider · Contexto del producto

> Resumen del producto para agentes y colaboradores. Las reglas de trabajo (ramas, PR, despliegues, SQL, límites) están en `CLAUDE.md` y mandan sobre este archivo. El estado del trabajo está en `docs/ESTADO.md`.

## 1. Qué es

Marketplace P2P de renta de equipos profesionales para eventos (audio, iluminación, video, producción), estilo Airbnb: ArtRider es la plataforma y cobra comisión; el Partner presta el servicio completo (entrega, instala, monitorea, retira). Los **paquetes** (combos armados) son el producto principal. Empieza en **Loja, Ecuador**; el plan es replicar ciudad por ciudad.

Problema que resuelve: organizar un evento hoy es cotizar por WhatsApp, sin precios claros, sin disponibilidad ni protección de pago; el dueño de equipos depende del boca a boca. Además, la mayoría de la gente no sabe qué equipo necesita (de ahí el Advisory).

## 2. Vocabulario (solo texto de UI; la base y el código no cambian)

- **Rider** = quien alquila (código: `client`).
- **Partner** = quien ofrece equipos (código: `provider`/`providers`).
- La web aún dice Cliente/Proveedor.

## 3. Reglas de negocio decididas

Cambiar cualquiera de estas reglas es una decisión de Emilio (ver `CLAUDE.md`).

- **Reserva por solicitud:** el Rider elige fecha y hora del evento; el Partner acepta o rechaza. Sin bloqueo automático de fechas (eventos de tarde/noche, desmontaje esa noche). El tiempo de instalación es informativo.
- **Precios en centavos.** El Partner fija lo que quiere ganar (ej. $80). ArtRider suma 15 % de comisión (el Rider ve $92) y 5 % de tarifa de servicio sobre ese subtotal ($96.60); redondeo "charm" a .99 solo sobre el total final. Comisión y tarifa se guardan por separado en configuración, no en el código. El Rider nunca ve la comisión ni lo que gana el Partner.
- **Pago al Partner:** 24 h después de terminada la reserva, si no hay problema. Mientras tanto "Por cobrar"; "Cobrado" solo tras registrar el pago. ArtRider retiene el dinero.
- **Antes del pago** Rider y Partner no ven datos del otro; el teléfono del Partner se revela al Rider una vez ACTIVE/PAID/COMPLETED. Toda comunicación previa va dentro del chat.
- **Carrito:** cada ítem es su propia reserva con su fecha, agrupadas por `orders`/`order_id`; se paga con un solo cobro. Rechazar o cancelar un ítem implica reembolso parcial.
- Facturación manual por ahora. Reseñas en ambos sentidos (Rider↔Partner) planeadas.

## 4. Stack

- Carpetas: `art-rider/` (web Next.js, fuera de uso), `artrider-mobile/` (Expo SDK 58, activa, pruebas en iPhone), `supabase/` (funciones y SQL).
- Móvil: React Native + Expo Router, TypeScript estricto, expo-secure-store, react-native-maps, Kushki vía WebView. Habla directo con Supabase (mismo esquema y RLS), sin capa REST.
- Backend: Supabase. Solo hay un proyecto y es **producción**: todo cambio sigue `CLAUDE.md`.
- Edge Functions: `kushki-charge`, `client-cancel-booking`, `provider-respond-booking`, `upload-listing-cover`.
- Pagos: Kushki en modo prueba (UAT).
- **pnpm siempre** (nunca npm/npx/yarn; solo `pnpm-lock.yaml`). uv para Python.
- RPCs principales: `create_booking`, `create_package_booking`, `create_cart_order`, `get_cart_total`, `get_client_bookings`, `get_client_order_detail`, `get_provider_bookings`, `provider_set_booking_status`, `provider_finalize_booking`, `get_my_conversations`, `get_listing_reviews`, `get_package_reviews`, `get_unavailable_dates`.

## 5. Estado del móvil (MVP casi completo)

Hecho y probado en dispositivo: auth y recuperación de contraseña, Home con búsqueda y filtros (4 tabs: Home/Reservas/Mensajes/Perfil), detalle de equipo y paquete, reseñas, mapa, favoritos, mensajería en tiempo real (borrador hasta el primer mensaje, archivar/eliminar), carrito y checkout Kushki, Mis Reservas con grupos y detalle de pedido, modo Partner (Hoy, Anuncios con wizard de equipos y paquetes, edición y vista previa, Calendario, aceptar/rechazar, reseñas, perfil).

Por probar en iPhone: detalle del pedido, pantalla "Solicitudes enviadas", wizard de paquete completo, Ganancias.

## 6. ArtRider Advisory (recomendador)

- Objetivo: que quien no sabe qué necesita reciba 3 paquetes recomendados (Básico/Recomendado/Completo) a partir de un wizard corto, usando metadatos de equipos y paquetes. Primero reglas y puntajes, luego ML cuando haya datos. El LLM solo interpreta texto libre y redacta la explicación.
- Reglas (ADV-001 a ADV-007): tipos de evento, lugares (exterior ⇒ respaldo de energía), actividades, puntaje por invitados, ECS = base + lugar + invitados + impactos (LOW ≤80, MEDIUM ≤160, HIGH ≤260, VERY_HIGH), perfil técnico **PTR** (complejidad, audio, luces, escenario, respaldo, presupuesto), dataset de feedback anonimizado y correcciones de un experto como etiquetas.
- Motor: wizard → PTR → filtros duros (fecha, capacidad, exterior ⇒ energía, presupuesto) → puntaje de ajuste (castiga más quedarse corto que sobredimensionar; precio, calificación, cercanía) → 3 paquetes con razón. Requiere metadatos nuevos en paquetes y equipos: niveles de audio/luces/escenario, rango de personas, interior/exterior, tipos de evento y especificaciones por equipo.
- **Decisión pendiente:** recomendar paquetes del catálogo al instante (MVP propuesto) o enviar a varios Partners y que gane el primero en responder.

## 7. Marketing

Videos cortos (30 s): gancho en la primera frase, explicación simple, cierre con pregunta. Mensaje central: "casi nadie sabe qué equipo necesita" → paquetes por número de personas. No prometer "garantizado"; sí es verdad: pago dentro de la app y reembolso si el Partner rechaza.
