# Convenciones del móvil

## Sistema de diseño

- Usar los tokens de color, tipografía, espaciado y radios. `useTheme` resuelve el tema de la app a partir de su esquema de color. Fuentes: `artrider-mobile/CLAUDE.md`, «Convenciones»; `artrider-mobile/src/constants/theme.ts` → `Colors`, `Type`, `Spacing`, `Radius`; `artrider-mobile/src/hooks/use-theme.ts` → `useTheme`; `artrider-mobile/src/hooks/use-color-scheme.ts` → `useColorScheme`.
- Para anchos y márgenes responsivos, usar `useLayout` y su `gutter`. Para la estructura de pestaña y las acciones, reutilizar `TabScreen`, `Button` e `IconButton`. Fuentes: `artrider-mobile/CLAUDE.md`, «Convenciones»; `artrider-mobile/src/hooks/use-layout.ts` → `useLayout`; `artrider-mobile/src/components/ui/TabScreen.tsx` → `TabScreen`; `artrider-mobile/src/components/ui/Button.tsx` → `Button`; `artrider-mobile/src/components/ui/IconButton.tsx` → `IconButton`.
- Usar `MinTouch` (44 puntos) como mínimo táctil. El botón pequeño toma su altura de ese token. Fuentes: `CLAUDE.md`, «Diseño»; `artrider-mobile/src/constants/theme.ts` → `MinTouch`; `artrider-mobile/src/components/ui/Button.tsx` → `Button`, `HEIGHT`.

## Vocabulario y nombres

- Escribir textos de interfaz en español y usar **Rider** para quien alquila y **Partner** para quien ofrece equipos. Los plurales son Riders y Partners. El código conserva identificadores como `client` y `provider`. Fuentes: `AGENTS.md` §1; `artrider-mobile/CLAUDE.md`, «Convenciones»; `artrider-mobile/src/constants/copy.ts` → `ROLE_CLIENT`, `ROLE_PROVIDER`, `ROLE_CLIENT_PLURAL`, `ROLE_PROVIDER_PLURAL`; `artrider-mobile/src/app/(provider)/_layout.tsx` → `ProviderTabs`.
- Centralizar los textos en `copy.ts` según la guía móvil. Hay literales existentes en pantallas y layouts, por ejemplo «Home» en las pestañas. Fuentes: `artrider-mobile/CLAUDE.md`, «Convenciones»; `artrider-mobile/src/constants/copy.ts` → `COPY`; `artrider-mobile/src/app/(tabs)/profile.tsx` → `ProfileScreen`; `artrider-mobile/src/app/(tabs)/_layout.tsx` → `AppTabs`.
- Las pantallas y componentes suelen usar PascalCase, como `HomeScreen.tsx` y `TabScreen.tsx`. Las rutas se nombran con el destino en minúsculas, como `cart.tsx`. Los hooks existentes incluyen `use-layout.ts` y `useAsyncData.ts`. Fuentes: `artrider-mobile/src/screens/home/HomeScreen.tsx` → `HomeScreen`; `artrider-mobile/src/components/ui/TabScreen.tsx` → `TabScreen`; `artrider-mobile/src/app/cart.tsx` → `CartRoute`; `artrider-mobile/src/hooks/use-layout.ts` → `useLayout`; `artrider-mobile/src/hooks/useAsyncData.ts` → `useAsyncData`.
- No verificado: una regla global que imponga una sola forma de nombrar archivos de hooks. Los ejemplos anteriores muestran las dos formas presentes.

## Carga, vacío y error

- `useAsyncData` distingue `loading`, `success`, `empty` y `error` y expone acciones de recarga y refresco. `toErrorInfo` prepara el error legible. Fuentes: `artrider-mobile/src/hooks/useAsyncData.ts` → `useAsyncData`; `artrider-mobile/src/utils/errors.ts` → `toErrorInfo`.
- En Reservas, `ReservationsContent` usa `Skeleton` para carga inicial, `EmptyState` cuando la lista está vacía y `ErrorState` para el fallo inicial. `RefreshErrorNotice` permite mostrar un fallo de refresco junto al contenido. Fuentes: `artrider-mobile/src/app/(tabs)/reservations.tsx` → `ReservationsContent`; `artrider-mobile/src/components/ui/Skeleton.tsx` → `Skeleton`; `artrider-mobile/src/components/ui/EmptyState.tsx` → `EmptyState`; `artrider-mobile/src/components/ui/ErrorState.tsx` → `ErrorState`, `RefreshErrorNotice`.
