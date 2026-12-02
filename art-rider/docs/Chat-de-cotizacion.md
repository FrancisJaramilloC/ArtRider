# Chat de cotización

La web abre el chat en `/cotizar`; `/cotizar?modo=formulario` mantiene el asistente anterior. La conversación vive en la pestaña. Solo al pulsar **Buscar propuestas** se guarda la ficha estructurada mediante la solicitud Advisory existente. No se guardan los mensajes del chat ni se inicia un pago.

## Interpretación

Sin configuración adicional, se reconocen etiquetas del catálogo, cifras, fechas ISO o DD/MM/AAAA, ciudades frecuentes y respuestas guiadas. No es un modelo entrenado con el catálogo. Para extracción más flexible, ejecutar Ollama en la misma máquina que el servidor Next, disponer de un modelo local instalado con soporte de JSON estructurado y definir `ADVISORY_OLLAMA_MODEL` con su nombre en el entorno privado del servidor; reiniciar Next. No se requiere un SDK. El destino es exclusivamente el servicio local de Ollama, no una URL indicada por el usuario. Solo usuarios autenticados invocan el modelo. Se validan las salidas contra el catálogo y se vuelve al intérprete básico si el servicio no responde. El modelo no fija precios, no firma ni reserva.

## Metadata y límites

| Categoría | Datos utilizados | Si faltan |
| --- | --- | --- |
| Audio | Cobertura declarada, potencia RMS, tipo de sistema | No se infiere cobertura a partir de la cantidad de invitados ni aptitud para exteriores. |
| Iluminación | Cantidad y tipo de luminarias, DMX | Se indica alcance no registrado o DMX no confirmado. |
| Paquetes | Cobertura en specs o capacidad publicada; equipos, cantidades y precios | Se verifican los componentes, su ciudad y stock; no se suma la cobertura individual como garantía. |
| Video, efectos y escenario | La ficha puede expresar la necesidad; el motor actual prioriza sonido e iluminación o los equipos incluidos en paquetes | No se promete cobertura de actividades sin equipos explícitos. |

Los conteos previos de equipos con fichas no son una constante del código. Para revisar la cobertura actual sin leer datos privados, ejecutar como consulta de solo lectura:

~~~sql
select category, count(*) as publicados,
       count(*) filter (where specs is not null and specs::jsonb <> '{}'::jsonb) as con_ficha,
       count(*) filter (where nullif(specs->>'cobertura_personas','') is not null) as con_cobertura
from public.listings where is_published and deleted_at is null group by category;
select count(*) as publicados,
       count(*) filter (where specs is not null and specs::jsonb <> '{}'::jsonb) as con_ficha
from public.packages where is_published and deleted_at is null;
~~~

## Precio y disponibilidad

El presupuesto del usuario está en dólares. El motor compara el total en centavos, con el servicio Advisory del 10%. Una propuesta no aparta unidades. Advisory y checkout consultan la misma disponibilidad por fecha. Si no se puede leer inventario o bloqueos se aborta, en vez de considerar que hay stock. En el checkout, un rider aceptado mantiene su precio acordado aunque cambie el precio público, pero no permite cobrar un carrito distinto o sin stock. Los proveedores se distinguen como Proveedor 1, 2, etc. antes del pago, manteniendo la regla de privacidad del flujo existente.

## Verificación

Desde art-rider: `npm run typecheck`, `npm run build` y `node --test tests/advisory-flow.test.mjs` (Node moderno con soporte de TypeScript y registerHooks). Las pruebas de flujo sustituyen únicamente los servicios externos; no llaman a Supabase ni a Kushki. Para aceptación integrada usar un proyecto de pruebas con claves vigentes y usuarios de proveedores distintos; confirmar la cotización, rechazar/aceptar el reemplazo de un carrito y repetir tras bloquear una unidad. No hace falta aplicar una migración para esta función.
