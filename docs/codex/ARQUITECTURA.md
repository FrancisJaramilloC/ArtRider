# Arquitectura móvil

## Carpetas y conexión

- `app/` define rutas de Expo Router. El layout raíz monta el navegador, que contiene los grupos `(auth)`, `(tabs)` y `(provider)`. Las rutas pueden montar una pantalla, como Home, o implementarla en el propio archivo, como Calendario. Fuentes: `artrider-mobile/src/app/_layout.tsx` → `RootLayout`, `RootNavigator`; `artrider-mobile/src/app/(tabs)/index.tsx` → `HomeRoute`; `artrider-mobile/src/app/(provider)/calendar.tsx` → `ProviderCalendarScreen`.
- Los archivos `[id].tsx` representan destinos con un identificador, como el detalle de una reserva. Fuentes: `artrider-mobile/src/app/booking/[id].tsx` → `ClientBookingDetailRoute`; `artrider-mobile/src/screens/bookings/ClientBookingDetailScreen.tsx` → `ClientBookingDetailScreen`.
- `screens/` organiza pantallas por dominio. `components/` contiene piezas de dominio y primitivas de `ui/`. Ejemplo: Reservas usa la tarjeta de pedido y la pantalla base de pestaña. Fuentes: `artrider-mobile/src/screens/bookings/ClientOrderDetailScreen.tsx` → `ClientOrderDetailScreen`; `artrider-mobile/src/app/(tabs)/reservations.tsx` → `ReservationsContent`; `artrider-mobile/src/components/bookings/OrderGroupCard.tsx` → `OrderGroupCard`; `artrider-mobile/src/components/ui/TabScreen.tsx` → `TabScreen`.
- `services/` concentra las operaciones de datos de cada dominio. El móvil usa directamente el cliente de `@supabase/supabase-js`, creado con configuración de la app y un adaptador de SecureStore. Ejemplo: Reservas solicita su lista por el servicio. Fuentes: `artrider-mobile/src/services/supabase.ts` → `createClient`, `ChunkedSecureStoreAdapter`; `artrider-mobile/src/app/(tabs)/reservations.tsx` → `ReservationsContent`; `artrider-mobile/src/services/bookingsService.ts` → `getClientBookings`.
- `contexts/` comparte sesión y tema mediante proveedores montados desde el layout raíz. `constants/` define tokens y textos, y `utils/` transforma datos como el estado de carga fallida en información para la UI. Fuentes: `artrider-mobile/src/app/_layout.tsx` → `RootLayout`; `artrider-mobile/src/contexts/AuthContext.tsx` → `AuthProvider`; `artrider-mobile/src/contexts/ColorSchemeContext.tsx` → `ColorSchemeProvider`; `artrider-mobile/src/constants/theme.ts` → `Colors`; `artrider-mobile/src/constants/copy.ts` → `COPY`; `artrider-mobile/src/utils/errors.ts` → `toErrorInfo`.
- Existen pagos, RLS, SQL y Edge Functions. Son áreas que no se tocan en este contexto. Fuentes: `docs/CONTEXTO_PRODUCTO.md` §4; `AGENTS.md` §2; `CLAUDE.md`, «Bloques delicados».

## RPC llamadas directamente desde el móvil

| Archivo | Función del servicio → RPC |
| --- | --- |
| `artrider-mobile/src/services/availabilityService.ts` | `getUnavailableDates` → `get_unavailable_dates`; `getListingTotalUnits` → `get_listing_total_units`; `fetchAvailableUnitsCount` → `get_available_units_count`; `getPackageUnavailableDates` → `get_package_unavailable_dates`. |
| `artrider-mobile/src/services/bookingsService.ts` | `getClientBookings` → `get_client_bookings`; `getClientBookingDetail` → `get_client_booking_detail`; `getClientOrderDetail` → `get_client_order_detail`; `submitReview` → `submit_review`. |
| `artrider-mobile/src/services/catalogService.ts` | `getListingRatings` → `get_listing_ratings`; `getListingReviews` → `get_listing_reviews`. |
| `artrider-mobile/src/services/messagesService.ts` | `getConversations` → `get_my_conversations`; `markMessagesRead` → `mark_messages_read`; `getOrCreateConversation` → `get_or_create_conversation`. |
| `artrider-mobile/src/services/packagesService.ts` | `getPackageReviews` → `get_package_reviews`. |
| `artrider-mobile/src/services/profileService.ts` | `getProviderAvatarUrl` → `get_provider_public_profile`. |
| `artrider-mobile/src/services/providerService.ts` | `getProviderBookings` → `get_provider_bookings`; `finalizeBooking` → `provider_finalize_booking`; `getListingCalendar` → `get_provider_listing_calendar`; `toggleBlockDate` → `provider_toggle_block_date`. |

- Delegación: Home llama a `getListingRatings` de catálogo, que invoca `get_listing_ratings`. Explorar combina los listados de catálogo y paquetes. Disponibilidad delega de `getAvailableUnitsCount` a `fetchAvailableUnitsCount`. Fuentes: `artrider-mobile/src/services/homeService.ts` → `getHomeData`; `artrider-mobile/src/services/catalogService.ts` → `getListingRatings`; `artrider-mobile/src/services/exploreService.ts` → `getExploreItems`; `artrider-mobile/src/services/availabilityService.ts` → `getAvailableUnitsCount`, `fetchAvailableUnitsCount`.
- Operaciones sin RPC directa: carrito, catálogo del Partner, favoritos y notificaciones consultan datos con el cliente. Fuentes: `artrider-mobile/src/services/cartService.ts` → `getCartItems`, `addToCart`, `removeFromCart`; `artrider-mobile/src/services/providerCatalogService.ts` → `getMyListings`, `getMyPackages`; `artrider-mobile/src/services/favoritosService.ts` → `getFavoritosEquipos`; `artrider-mobile/src/services/notificationsService.ts` → `getMyNotifications`; `artrider-mobile/src/services/getMyProviderId.ts` → `getMyProviderId`.
- No verificado: ejecución de las RPC en un entorno remoto. El inventario cita los puntos de llamada del código móvil.

## Tabs de Rider

| Etiqueta y ruta | Qué abre |
| --- | --- |
| Home, `index` | Catálogo con búsqueda y filtros. `artrider-mobile/src/app/(tabs)/_layout.tsx` → `AppTabs`; `artrider-mobile/src/app/(tabs)/index.tsx` → `HomeRoute`; `artrider-mobile/src/screens/home/HomeScreen.tsx` → `HomeScreen`. |
| Reservas, `reservations` | Lista de reservas y pedidos agrupados. `artrider-mobile/src/app/(tabs)/_layout.tsx` → `AppTabs`; `artrider-mobile/src/app/(tabs)/reservations.tsx` → `ReservationsScreen`, `groupBookings`. |
| Mensajes, `messages` | Conversaciones y entrada al chat. `artrider-mobile/src/app/(tabs)/_layout.tsx` → `AppTabs`; `artrider-mobile/src/app/(tabs)/messages.tsx` → `MessagesScreen`, `ConversationsContent`. |
| Perfil, `profile` | Cuenta, edición de perfil, favoritos y entrada al modo Partner. `artrider-mobile/src/app/(tabs)/_layout.tsx` → `AppTabs`; `artrider-mobile/src/app/(tabs)/profile.tsx` → `ProfileScreen`. |

## Tabs de Partner

| Etiqueta y ruta | Qué abre |
| --- | --- |
| Home, `today` | Pantalla Hoy, con el panorama de reservas y accesos a Calendario y Ganancias. `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`; `artrider-mobile/src/app/(provider)/today.tsx` → `ProviderTodayRoute`; `artrider-mobile/src/screens/provider/ProviderTodayScreen.tsx` → `ProviderTodayScreen`. |
| Calendario, `calendar` | Agenda con filtro por equipo y entrada al detalle de reserva. `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`; `artrider-mobile/src/app/(provider)/calendar.tsx` → `ProviderCalendarScreen`, `openBooking`. |
| Anuncios, `listings` | Listado de equipos y paquetes propios con acceso a creación y edición. `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`; `artrider-mobile/src/app/(provider)/listings.tsx` → `ProviderListingsRoute`; `artrider-mobile/src/screens/provider/MyListingsScreen.tsx` → `MyListingsScreen`, `ListingRow`, `PackageRow`. |
| Mensajes, `messages` | Conversaciones y acceso al chat. `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`; `artrider-mobile/src/app/(provider)/messages.tsx` → `ProviderMessagesRoute`; `artrider-mobile/src/screens/provider/ProviderMessagesScreen.tsx` → `ProviderMessagesScreen`. |
| Menú, `menu` | Perfil, reseñas, configuración del negocio y regreso al modo Rider. `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`; `artrider-mobile/src/app/(provider)/menu.tsx` → `ProviderMenuRoute`; `artrider-mobile/src/screens/provider/ProviderMenuScreen.tsx` → `ProviderMenuScreen`. |
