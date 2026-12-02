# Tarea areas-tactiles
Implementador: codex
Alcance: artrider-mobile/src/screens/auth/RegisterScreen.tsx, artrider-mobile/src/components/ui/CheckboxRow.tsx, artrider-mobile/src/components/provider/ManagedRow.tsx, artrider-mobile/src/components/ui/Switch.tsx
Objetivo: ampliar a 44 px (usa MinTouch de artrider-mobile/src/constants/theme.ts, no numeros sueltos) la zona tactil de los enlaces "Terminos" y "Politica de Privacidad" en Registro (RegisterScreen, lineas ~156 y ~160) y del interruptor "Publicado" en Anuncios del Partner (ManagedRow y Switch). Si en el interruptor el contenedor tactil ya mide 44 px o mas (Switch.tsx ya fija minHeight y minWidth en MinTouch), no lo cambies y dilo en resumen.md.
Hecho cuando: scripts/verificar.ps1 da OK; cada elemento del Objetivo tiene una zona tactil de al menos MinTouch x MinTouch (por ejemplo con hitSlop o un contenedor con minHeight), comprobable leyendo el codigo; el diff solo toca los archivos de Alcance.
Sin cambiar: aspecto visual (tamano de letra, colores, espaciado visible), textos, logica de negocio, dependencias, comportamiento de la pantalla.
Prohibido: pagos, RLS, SQL, Edge Functions, llaves, .env, art-rider/, supabase/
Prueba en iPhone necesaria: si
