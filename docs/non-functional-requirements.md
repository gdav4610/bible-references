# Requisitos no funcionales — bible-references

Instancia de la plantilla de la skill `nfr-docs:nfr-document` rellenada con el estado **real** del sistema a
**2026-09-01**, tras publicar la versión 14 de la Lambda.

## Procedencia de cada dato

El valor de este documento depende de que no se confunda lo medido con lo deseado. Cada celda
lleva una marca:

| Marca | Significado |
|---|---|
| **✔** | Verificado hoy contra la API de AWS o contra el código del repositorio |
| **◐** | Medido hoy, **una sola muestra** desde el portátil a través de CloudFront: sirve para el orden de magnitud, no como percentil |
| **✖** | Sin dato, y en la celda se explica por qué |
| **▷** | Propuesta mía, **no acordada**: hay que decidirla antes de darla por buena |

> **Segunda revisión, 2026-09-01.** La primera versión daba por perdida la latencia entera; la
> segunda la midió pero mezclando ventanas de tiempo. Esta fija una sola ventana para todo el
> documento y corrige lo que estaba mal:
>
> | Afirmación anterior | Realidad |
> |---|---|
> | «No hay percentiles» | Los hay: API Gateway y Lambda los publican |
> | p95 del backend = 539 ms | **2.467 ms** — el 539 salía de otra ventana |
> | 44 peticiones de usuario al día | **~11/día** llegan a la función |
> | 4 respuestas 404 en `/api/strongs/H430/details` | **No existe ninguna**: error de tabulación |
> | Latencia por endpoint: imposible | **Resuelta** con el access log del stage, activado hoy |
>
> Lo que sigue siendo cierto y conviene no perder de vista: **ninguna de las tres métricas de
> latencia mide la petición de un usuario real sin contaminación**. Cada una mezcla una
> población distinta, y el apartado 3.1 lo desglosa.

---

## Semáforo: comportamiento real frente a lo normal y a los límites

**Revisión del 2026-12-11.** Ventana **normal**: 2026-11-05 00:00 → 2026-12-05 00:00 UTC (30 días).
Ventana **actual**: 2026-12-05 00:00 → 2026-12-12 00:00 UTC (7 días). Las métricas que salen del
access log del stage solo cubren 14 días (retención): su «normal» son los 7 días anteriores.

**Cómo se pone el color**, en cada fila, con dos comparaciones; manda la peor:

| | 🟢 | 🟡 | 🔴 |
|---|---|---|---|
| **Frente al límite** (pico actual ÷ límite) | < 50 % | 50–80 % | ≥ 80 %, o el límite ya rechazó tráfico legítimo |
| **Frente a lo normal** | Dentro del rango normal | Fuera del rango normal, en la dirección mala | Fuera, y además cruza un umbral de §14 |

⚪ = muestra insuficiente (menos de 50 peticiones en la ventana para un percentil): no se colorea.

| Señal | Normal | Actual | Límite | Uso | Estado | Reacción | |
|---|---|---|---|---|---|---|---|
| Tráfico pico | 13 peticiones/min (0,22 rps) | 3/min (0,05 rps) | 10 rps del stage | 0,5 % | 🟢 | — | ✔ |
| Bloqueos del WAF de CloudFront (`RateLimitPorIP`) | 3 días con bloqueos (22–463/día) | 1 | 150 / 5 min por IP | — | 🟢 | Si aparecen a diario: averiguar si son usuarios (sin logs del CDN no se distingue) | ✔ |
| Concurrencia máxima | 2 | 1 | 12 reservada | 8 % | 🟢 | — | ✔ |
| Throttles y errores de la Lambda | 0 | 0 | — | — | 🟢 | — | ✔ |
| Latencia del backend p95 (`IntegrationLatency`) | **3.560 ms** (n = 480) | 1.898 ms (n = 36) | ▷ 2,5 s (NFR-08) | — | ⚪ | La normal ya supera el umbral: ver NFR-08 | ✔ |
| Latencia máxima | 7.560 ms | 3.020 ms | 29 s (integración de API Gateway) | 10 % | 🟢 | — | ✔ |
| Duración máxima de la función | 6.737 ms | 3.013 ms | 30 s (timeout) | 10 % | 🟢 | — | ✔ |
| 5xx en API Gateway | 0–3 al día | 0 | — | — | 🟢 | — | ✔ |
| Tamaño de respuesta máximo | 855 KB | 63 KB | 6 MB (invocación síncrona) | 1 % | 🟢 | — | ✔ |
| Conexiones a RDS | 7 | 2 | 36 (12 entornos × pool de 3) | 6 % | 🟢 | — | ✔ |
| CPU de RDS | media 4 %, máx diario 55 % | media 4 %, máx 51 % | Créditos de `db.t4g.micro` | Sin cobro de excedente | 🟢 | El saldo vuelve a 0 en cada arranque: es normal | ✔ |
| Swap de RDS | 4–19 MB al día; **un episodio de 177 MB** (2026-11-22 16:00 CDMX) | máx 10 MB | Memoria de 1 GiB: ~160 MB disponibles es su estado normal | — | 🟡 | Vigilar: si el swap supera 50 MB, mirar Performance Insights **antes de 7 días** (su retención) | ✔ |
| Almacenamiento de RDS | 18,3 GB libres | 18,3 GB libres | 20 GB | 9 % | 🟢 | — | ✔ |
| Coste mensual | sep 20,21 · oct 20,49 · nov 20,57 USD | dic, día 11: 7,10 USD; previsión del presupuesto 18,95 USD | 25 USD (NFR-07, desde el 2026-12-11) | **82 %** | 🔴 | Umbral elegido sobre lo real: estará 🔴 mientras el gasto no baje de 20 USD. Un salto se ve en la alarma (25 USD) y en el aviso del presupuesto (80 % = 20 USD real). Recortar: RDS ~13 USD/mes, WAF regional ~6,8 | ✔ |

**El episodio de swap del 2026-11-22**, investigado el 2026-12-11: en la misma franja de 15 min
las conexiones a RDS pasaron de 1–2 a **5** y las lecturas de disco se multiplicaron por 5, con
11 peticiones a la API y sin ninguna escritura en CloudTrail (ni despliegue ni cambio en RDS);
la copia empieza a las 16:32, después. Encaja con varios entornos de la Lambda vivos a la vez
y alguna lectura grande, pero **la causa no se puede confirmar**: el access log retiene 14 días
y los logs de la función se recortaron a 14 días el 2026-12-11, lo que borró los de esa fecha.
Performance Insights (7 días) muestra la base casi ociosa: la carga de la aplicación es
despreciable frente a la monitorización interna de RDS.

> **Corrección del 2026-12-11.** La primera versión de este semáforo marcaba 🔴 la memoria por
> estar al 84 % de uso. Ese 84 % es el estado normal de Postgres en un `db.t4g.micro`, no un
> riesgo: la regla saldría roja siempre. La señal útil es el swap.

**Resumen:** 🔴 coste (umbral de 25 USD fijado sobre lo real); 🟡 swap de RDS; ⚪ latencia, con la normal ya por encima de su umbral;
el resto 🟢, con mucho margen. Lo cerca que está cada límite no depende del tráfico (que es
mínimo), sino de la instancia de RDS y del presupuesto.

---

## 1. Identificación

| Campo | Valor | |
|---|---|---|
| Servicio | `bible-references` — API de lectura de texto bíblico y códigos Strong | ✔ |
| Responsable | Una persona, sin equipo ni guardia | ✔ |
| Fecha de la versión | 2026-09-01 | |
| Estado | **Borrador**: describe la realidad, no compromisos acordados | |
| Documentos relacionados | `aws-architecture.md`, `wiki/`; plantilla en la skill `nfr-docs:nfr-document` | ✔ |

### Alcance

- **Entra:** la API `/api/*` servida por CloudFront → API Gateway → Lambda → RDS, y su base de
  datos.
- **No entra:** el frontend (`biblia-frontend`, repositorio y pipeline propios), aunque
  comparta distribución de CloudFront.

### Perfil de uso

Ventana fija **2026-08-26 02:42 → 2026-09-02 02:42 UTC**. Todas las cifras del documento usan
esta misma ventana; mezclarlas con otra fue el origen de los errores de la primera versión.

| Campo | Valor | |
|---|---|---|
| Peticiones al stage | **681 en 7 días** ≈ 97/día ≈ **0,001 rps de media** | ✔ |
| De ellas, llegan a la Lambda | **101 (15 %)**. Las otras **580 las rechaza API Gateway sin invocar la función** | ✔ |
| Respuestas 4xx | **604** = 580 (rechazos de API Gateway) + 24 (filtros de origen de la aplicación) | ✔ |
| Respuestas 5xx | **1 en 7 días** | ✔ |
| Respuestas 200 en `/api` | **76** | ✔ |
| Invocaciones de la Lambda | **1.193**, de las cuales **1.092 (92 %) son `bible-keep-warm`** contra `/actuator/health` | ✔ |
| Errores y throttles de la Lambda | **0 y 0** | ✔ |
| Peticiones reales de usuario | **~11/día llegan a la función**, y una parte de esas fueron pruebas propias esta semana | ✔ |
| Usuarios concurrentes | Sin dato: sin logs de acceso del CDN no hay sesiones que contar | ✖ |
| Proporción lectura / escritura | **100 / 0** | ✔ |
| Crecimiento a 12 meses | Sin previsión escrita | ✖ |

**La aritmética cuadra al dígito**, y esa es la prueba de que el modelo es correcto: el log de
la aplicación registró **exactamente 101** peticiones a `/api`, y 604 = 580 + 24.

**El tráfico real de usuario es minúsculo y está enterrado en ruido**: de cada 100 peticiones
que llegan al stage, 89 son 4xx, y de cada 100 invocaciones de la función, 92 son el ping de
calentamiento. Cualquier percentil que no separe esas tres poblaciones mide otra cosa.

> Lo que sigue sin saberse es el lado humano: cuántas personas distintas hay detrás de esas
> ~11 peticiones diarias, y si alguien intenta usar la API de noche. Eso exige logs de acceso
> del CDN, que el plan gratuito no permite.

---

## 2. Convenciones de medida

| Concepto | Acordado | |
|---|---|---|
| Punto de medida | **Origen**: API Gateway y Lambda. El borde no se puede medir | ✔ |
| Ventana de evaluación | 30 días naturales | ▷ |
| Percentiles seguidos | `p50/p90/p95/p99` de `Latency`, `IntegrationLatency` y `Duration`. Desde el 2026-09-01, también **por endpoint** vía el access log del stage | ✔ |
| Qué cuenta como error | 5xx y 504 por integración; los 403 de los filtros de origen **no** | ▷ |
| Peticiones excluidas | `bible-keep-warm` (invoca el alias directamente, no pasa por API Gateway) | ✔ |
| Ventanas excluidas | Pruebas de carga contra producción: **2026-12-12 01:47 → 01:53 UTC** | ✔ |
| Fuente de verdad | CloudWatch: `Count`, `4XXError`, `5XXError`, `Latency` e `IntegrationLatency` del stage; `Duration`, `Invocations`, `Errors` y `Throttles` de la función; Logs Insights para el desglose por ruta | ✔ |

**Restricción de fondo:** los logs de acceso de **CloudFront** siguen bloqueados por el plan
gratuito. Sin ellos no hay latencia desde el borde, ni forma de saber a quién bloqueó una regla
del WAF. Lo que sí se cerró el 2026-09-01 es el tramo del origen: el access log del stage de API
Gateway da ruta, IP, agente y latencia por petición.

---

## 3. Latencia

### 3.1 Percentiles reales de CloudWatch

Ventana fija **2026-08-26 02:42 → 2026-09-02 02:42 UTC**, en milisegundos. **Existen tres
métricas de latencia y cada una está contaminada por una población distinta**; ninguna aísla
por sí sola la petición de un usuario real.

| Métrica | Qué mide | n | p50 | p90 | p95 | p99 | máx | Contaminada por | |
|---|---|---|---|---|---|---|---|---|---|
| API GW `Latency` | Extremo a extremo en el stage | 681 | **4** | 84 | 367 | 1.996 | 6.565 | Los 580 rechazos que no llegan a la Lambda, muy rápidos: por eso el p50 es de 4 ms | ✔ |
| API GW `IntegrationLatency` | Lo que tarda el backend visto por API Gateway | 101 | **120** | 1.767 | **2.467** | 3.628 | 6.535 | Los 24 rechazos de los filtros de origen, y sobre todo los arranques en frío | ✔ |
| Lambda `Duration` | Ejecución de la función | 1.193 | **24** | 141 | 591 | 1.549 | 5.762 | Los 1.092 pings de calentamiento (92 % del total) | ✔ |

**`IntegrationLatency` es la única que describe el backend**: excluye el calentamiento y excluye
lo que API Gateway rechaza sin invocar. Y su forma dice algo incómodo: p50 de **120 ms** frente
a p90 de **1,8 s**. Esa distancia no es variabilidad, es **una población distinta metida
dentro**: los arranques en frío.

> **Corrección respecto a la versión anterior de este documento.** Ahí figuraba un p95 de 539 ms
> para `IntegrationLatency`. Estaba calculado sobre otra ventana —una que incluía el 25 de
> agosto, un día en que 197 peticiones llegaron todas a la integración y arrastraron la
> distribución hacia abajo—. Con la ventana alineada al resto del documento, **el p95 real es de
> 2.467 ms**.

### 3.2 Arranque en frío: la cifra documentada era otra cosa

| Medida | Valor | n | |
|---|---|---|---|
| `Restore Duration` de SnapStart | **p50 635 ms · p90 705 ms · máx 763 ms** | 124 restauraciones en 7 días (~18/día) | ✔ |

> **Corrección.** La documentación del proyecto habla de «2,4 s de mediana y hasta 3,7 s» para
> SnapStart. Eso es la **primera petición completa** medida desde fuera, no la restauración: la
> restauración en sí son ~0,64 s. El resto es el trabajo de la primera invocación —reanudar el
> pool, JIT— más la red. Conviene no citar los 2,4 s como si fueran coste de SnapStart.

### 3.3 Por qué el p90 del backend está en 1,8 segundos

Las dos cifras de arriba se explican entre sí. Hay **~18 restauraciones al día** y solo **~11
peticiones reales de usuario al día**: es decir, el tráfico es tan escaso que **una fracción
grande de las peticiones reales cae en un entorno que acaba de restaurarse**.

No es un problema de rendimiento del código: el p50 de 120 ms dice que, en caliente, la
aplicación responde bien. Es un problema de **densidad de tráfico**, y la mitigación conocida ya
está identificada: ampliar la ventana de `bible-keep-warm` de 09:00–21:55 a 07:40–23:10 para
cubrir toda la franja en que RDS está arriba. No lo elimina —el entorno también se recicla
dentro de la ventana caliente— pero recorta las dos franjas de 2 h 35 min en que hoy **toda**
petición paga restauración.

> **Hecho el 2026-12-11**, por otro camino: en vez de ampliar el calentamiento se acortó la
> ventana de RDS a **10:00–22:00**, y `bible-keep-warm` la cubre entera (10:00–21:55).

### 3.4 Reparto por estado

Del log de acceso de la aplicación, misma ventana. Son los únicos estados que existen:

| Estado | Peticiones | Qué son | |
|---|---|---|---|
| 200 | **1.167** | 1.091 de `/actuator/health` (calentamiento) + 76 de `/api` | ✔ |
| 403 | **24** | Filtros de origen: 10 desde `www` (raspador), 4 desde el dominio `cloudfront.net`, el resto sin cabecera o pruebas propias | ✔ |
| 500 | **1** | Un único error en 7 días | ✔ |

> **Corrección respecto a la versión anterior.** Ahí se afirmaba que había 4 respuestas 404 en
> `/api/strongs/H430/details`. **No existe ninguna**: fue un desajuste de columnas al tabular la
> salida de Insights. Agrupando solo por estado, en siete días la aplicación no ha devuelto un
> solo 404.

### 3.5 Objetivos

**No hay objetivos acordados.** Propuesta, anclada a lo medido:

| Ámbito | p50 ▷ | p95 ▷ | p99 ▷ | Real hoy | Cómo se verifica |
|---|---|---|---|---|---|
| Backend (`IntegrationLatency`) | 150 ms | 2,5 s | 4 s | p50 120 · p95 2.467 · p99 3.628 | Directo, la métrica existe |
| Backend **en caliente** | 150 ms | 400 ms | 800 ms | Sin separar todavía | Log de acceso del stage, filtrando restauraciones |
| Restauración de SnapStart | 650 ms | 750 ms | 800 ms | p50 635 · p90 705 · máx 763 | Insights sobre `Restore Duration` |

El p95 propuesto de 2,5 s **no es un objetivo ambicioso, es la realidad de hoy escrita como
umbral**. Lo honesto es fijar un objetivo agresivo para el caso caliente y tratar el arranque en
frío como una población aparte, en vez de esconder los dos en un solo número.

### 3.6 Medición por endpoint: resuelta el 2026-09-01

`metricsEnabled` sigue en `false` —las métricas por método de API Gateway cuestan ~6 USD/mes
estimados, contra una factura mensual de menos de 12—. La alternativa resultó mejor y más
barata: **se activó el access logging del stage**. ✔

| Elemento | Valor |
|---|---|
| Log group | `/aws/apigateway/bible-references-api/prod`, retención **14 días** |
| Rol | `APIGatewayCloudWatchLogsRole`, registrado a nivel de cuenta |
| Campos | `requestId`, `ip`, `agente`, `metodo`, `ruta`, `recurso`, `estado`, `integracion`, `latencia`, `latenciaIntegracion`, `bytes`, `error` |
| Coste | ~1 MB/mes: céntimos |

Con eso se obtiene, por petición y sin tocar el código: la ruta pedida **aunque no exista**, si
llegó o no a la función (`integracion` en `-`), y **la latencia de integración por endpoint**,
que era el dato que faltaba. La opción que había propuesto antes —añadir el tiempo a la línea de
log de la aplicación— ya no hace falta.

---

## 4. Rendimiento y capacidad

| Métrica | Objetivo | Límite duro | Origen | |
|---|---|---|---|---|
| Peticiones sostenidas | Sin objetivo | **10 rps** | Throttling del stage `prod` | ✔ |
| Ráfaga | Sin objetivo | **20** | Throttling del stage | ✔ |
| Ejecuciones concurrentes | — | **12** | Concurrencia reservada de la Lambda | ✔ |
| Tiempo máximo de ejecución | — | **30 s** | Timeout de la función | ✔ |
| Memoria | — | 2048 MB | Configuración de la función | ✔ |
| Tamaño de respuesta | < 3 MB | **6 MB** | Invocación síncrona de Lambda | ✔ |
| Versículos por búsqueda | 500 por defecto | **2.000** | `IBibleService.MAX_SEARCH_LIMIT`; ~1,4 KB/versículo ⇒ ~2,8 MB | ✔ |
| Apariciones en `/strongs/{code}/details` | — | **2.000**, con `truncated` | `IStrongService.MAX_DETAIL_KEYWORDS`; ~330 B/aparición ⇒ ~0,7 MB | ✔ |
| Conexiones a RDS | — | Techo efectivo = 12 entornos × pool | ✔ |
| Filas en `bible_verses` | — | ~31.000 | ✔ |

**Comportamiento al saturar:** rechazar rápido. 429 en el stage sin invocar la función; el WAF
del borde bloquea antes con 403. Es deliberado: cada rechazo que ocurre **después** de invocar
la Lambda se factura igual que una petición legítima.


---

## 5. Disponibilidad

### 5.1 Ventana de servicio

| Campo | Valor | |
|---|---|---|
| Horario comprometido | **10:00–22:00 (America/Mexico_City)**, todos los días, desde el 2026-12-11 (antes 07:40–23:10) | ✔ |
| Fuera de esa franja | RDS **parada a propósito** (`bible-rds-stop` / `bible-rds-start`) | ✔ |
| Disponibilidad bruta 24×7 equivalente | **50 %** (12 h de 24 h; antes ~64,6 %) | ✔ (derivado) |
| ¿La parada cuenta como indisponibilidad? | **No.** Es una decisión de coste, no una avería | ✔ |

> Este es el ejemplo de por qué la ventana se define antes que el porcentaje: sin acotarla,
> cualquier SLO de dos nueves sería falso de partida.

### 5.2 Objetivo

**No hay SLO acordado.** Dentro de la ventana de servicio, la propuesta:

| Componente | SLO ▷ | Definición de «disponible» | Cómo se mide | |
|---|---|---|---|---|
| API `/api/*` | 99,0 % | 2xx o 4xx de negocio ante una petición bien formada | `Count` menos `5XXError` del stage | ✔ (métrica existe) |
| Frontend (S3 + CDN) | 99,9 % | — | Fuera de alcance de este documento | |
| RDS | Igual que la API | Instancia `available` dentro de la ventana | `describe-db-instances` | ✔ |

### 5.3 Tolerancia a fallos

| Escenario | Comportamiento hoy | |
|---|---|---|
| Caída de una zona | **Caída del servicio.** RDS es Single-AZ | ✔ |
| RDS no alcanzable | 500 en ~5 s: `connection-timeout` de Hikari a 5 s y `connectTimeout` de pgjdbc a 2 s, puestos precisamente para no colgarse 30 s | ✔ |
| Petición fuera de la ventana | 500 rápido, no 504 tras medio minuto | ✔ |
| Despliegue defectuoso | `update-alias` de `live` a la **26** (o la 25, la 24); sirve la 27 desde el 2026-12-11; 13–23 borradas. El workflow ya lo hace solo si su health check falla por el alias | ✔ |
| Pérdida de la función | Reconstrucción manual: **no hay infraestructura como código con estado adoptado** | ✔ |

---

## 6. Presupuesto de error

Ventana de servicio: 12 h/día × 30 días = **21.600 min/mes** (desde el 2026-12-11; antes 27.900).

| SLO | Presupuesto mensual dentro de la ventana |
|---|---|
| 99,0 % ▷ | 216 min (3 h 36 min) |
| 99,5 % | 108 min (1 h 48 min) |
| 99,9 % | 22 min |

| Campo | Valor | |
|---|---|---|
| SLO elegido | Ninguno acordado | ✖ |
| Consumo actual | **No se mide.** No hay panel ni cálculo de presupuesto | ✖ |
| Política de congelación | No existe | ✖ |

> Con un solo operador y sin guardia, una política formal de congelación probablemente sea
> ceremonia inútil. Lo que sí falta y sí serviría es **saber cuánto se ha fallado**: hoy no hay
> forma de responder a eso.

---

## 7. Consistencia de datos

| Dato | Modelo | Ventana | |
|---|---|---|---|
| Versículos, keywords, palabras Strong | Eventual | Hasta **24 h** | ✔ |
| — | Es dato de referencia que **no cambia**: el desfase solo importa al corregir una errata | ✔ |

### Cachés declaradas

| Caché | Ámbito | TTL | Clave                              | Invalidación | |
|---|---|---|------------------------------------|---|---|
| CloudFront | Global | **No cachea `/api/*`**: política `Managed-CachingDisabled` (TTL 0) | — | — | ✔ medido 2026-12-02 |
| Caffeine `chapters` | Por instancia | 24 h | `idBible_idBook _chapter_idVerse`  | Expiración o reciclado del entorno | ✔ |
| Caffeine `strongStats` | Por instancia | 24 h | Código en mayúsculas               | Ídem | ✔ |
| Caffeine `strongDetails` | Por instancia | 24 h | Lista `[código, transliterada, traducida, idBook]` | Ídem | ✔ |

Límite común: `maximumSize=500`, `expireAfterWrite=24h`; **`strongDetails` lleva el suyo, `maximumSize=50`** (`app.cache.strong-details-spec`, aplicado por `config.CacheConfig`): su condición solo filtra por código y cada entrada pesa hasta ~0,7 MB, así que el peor caso queda en ~35 MB sobre 2048 MB. Solo entra lo que autorizan
`ChapterRef.isCacheable()` (9 capítulos) y `StrongCode.isPopular()` (3 códigos), ambos en `model`. ✔

**Endpoints con `no-store` deliberado**: `/api/bible/search` y `/api/strongs/{code}/details`,
cuya respuesta depende de query params. Hoy CloudFront no cachea `/api/*`, así que el `no-store`
es preventivo: si se activara la caché con `CachingOptimized`, su clave no lleva query strings y
serviría la respuesta de una petición a otra. El `public` de los capítulos y códigos populares
solo lo aprovecha hoy el navegador. ✔ medido 2026-12-02

### Transacciones

| Campo | Valor | |
|---|---|---|
| Operaciones atómicas | Ninguna: no hay escrituras | ✔ |
| Idempotencia | Trivial: todo son `GET` | ✔ |
| Transacciones | `@Transactional(readOnly = true)`, y la caché envuelve por fuera (`@EnableCaching(order = HIGHEST_PRECEDENCE)`), de modo que un acierto no abre transacción | ✔ |

---

## 8. Durabilidad y recuperación

| Campo | Objetivo ▷ | Real | |
|---|---|---|---|
| RPO | 24 h | Copias automáticas, retención **7 días** | ✔ |
| RTO | 4 h | **Sin medir**: nunca se ha restaurado | ✖ |
| Protección contra borrado | — | `DeletionProtection: true` | ✔ |
| Cifrado en reposo | — | Activo | ✔ |
| Última restauración probada | — | **Ninguna** | ✖ |
| Copia del artefacto desplegado | — | `bible-references-lambda.jar` (v17) y `archivo/…-v16.jar`, **pero la regla `expirar-artefactos-antiguos` borra todo el bucket a los 30 días**: sin despliegue antes del 2026-11-19, no queda ninguno. La copia que perdura es la de cada versión publicada de Lambda | ✔ |

> **El riesgo mayor no es la base de datos, es el código.** El artefacto que sirve producción
> se construye desde el árbol de trabajo local; la base de datos tiene copias y protección
> contra borrado, y el código que la consulta no.

---

## 9. Seguridad

### 9.1 Autenticación y autorización

| Campo | Valor | |
|---|---|---|
| Autenticación de usuarios | **Ninguna.** API pública de solo lectura sobre texto público | ✔ |
| Autorización | No aplica | ✔ |
| Identidad del origen | Cabecera secreta `X-Origin-Verify` inyectada por CloudFront y exigida por `OriginVerifyFilter` | ✔ |
| Identidad del cliente | `X-Client-Origin` exigida por `OriginValidationFilter` (403 sin ella) | ✔ |

### 9.2 Datos

| Categoría | ¿Se trata? | Dónde | Cifrado | |
|---|---|---|---|---|
| Datos personales | **No** | — | — | ✔ |
| Credenciales | Sí | Variables de entorno de la función | En reposo, por Lambda | ✔ |
| Datos de negocio | Texto bíblico, público | RDS | Sí, en reposo y en tránsito | ✔ |
| Logs con IP | Sí, en logs de aplicación | `/aws/lambda/bible-references` | — | ✔ |

### 9.3 Superficie expuesta

| Punto de entrada | ¿Público? | Protección | |
|---|---|---|---|
| CloudFront `escrituraclave.com` | Sí | WAF: 3 grupos gestionados + `RateLimitPorIP` | ✔ |
| **URL de ejecución de API Gateway** | **Sí** | Throttling, WAF regional y `OriginVerifyFilter` — pero el 403 llega **después** de invocar y facturar la función | ✔ |
| RDS | No | Sin IP pública, SG dedicado | ✔ |
| Rutas no declaradas | — | API Gateway responde `Missing Authentication Token` **sin invocar** la Lambda (comodín eliminado el 2026-08-25) | ✔ |

> **Un endpoint nuevo en el código exige declarar su ruta en API Gateway**, o dará 403 en
> producción aunque el código sea correcto.

### 9.4 Limitación de tasa

| Capa | Ámbito | Límite | Respuesta | ¿Invoca la función? | |
|---|---|---|---|---|---|
| WAF en CloudFront | Por IP | 150 / 5 min | 403 | No | ✔ |
| Throttling del stage | Global | 10 rps, ráfaga 20 | 429 | No | ✔ |
| WAF regional | Por IP | 500 / 5 min | 403 | No | ✔ |
| Concurrencia reservada | Global | 12 | 500 vía `Throttles` | — | ✔ |
| `OriginVerifyFilter` | Petición | — | 403 | **Sí, ya facturada** | ✔ |

Shield Standard activo y gratuito con CloudFront (L3/L4). Shield Advanced **no** contratado. ✔

### 9.5 Secretos

| Secreto | Dónde | Última rotación | |
|---|---|---|---|
| `X-Origin-Verify` | Configuración de CloudFront y variable de entorno de la función; **desde el 2026-12-11, también en el state de Terraform en S3; desde el 2026-12-22, en SSM `/bible-references/lambda/ORIGIN_VERIFY_SECRET` en lugar de `infra/secretos.auto.tfvars`** | 2026-08-23 | ✔ |
| Contraseña de RDS | Variable de entorno de la función; **desde el 2026-12-11, también en el state en S3; desde el 2026-12-22, en SSM `/bible-references/lambda/SPRING_DATASOURCE_PASSWORD` en lugar de `infra/secretos.auto.tfvars`** (rotarla: cambiar el parámetro y aplicar `infra/`) | **Nunca rotada** — pendiente desde que el puerto 5432 estuvo abierto a internet | ✔ |

### 9.6 Cumplimiento

Sin requisitos aplicables: no se tratan datos personales ni regulados. ✔

---

## 10. Observabilidad

| Señal | Existe | Retención | Atribución | |
|---|---|---|---|---|
| Logs de aplicación | Sí | **14 días** desde el 2026-12-11 (antes, para siempre) | Solo de lo que llega a ejecutarse | ✔ |
| Logs de acceso del CDN | **No** | — | — | ✔ (bloqueado por el plan) |
| Métricas del stage y la función | Sí | Estándar de CloudWatch | No | ✔ |
| Latencia agregada (stage y función) | **Sí** | Estándar de CloudWatch | No | ✔ |
| **Logs de acceso del stage** | **Sí, desde el 2026-09-01** | **14 días** | **Sí**: IP, agente, ruta y latencia por petición | ✔ |
| Latencia por endpoint | **Sí, desde el 2026-09-01** | 14 días | Vía `latenciaIntegracion` + `recurso` del access log | ✔ |
| Trazas distribuidas | **No** | — | — | ✖ |

| Alarma | Umbral | Destinatario | |
|---|---|---|---|
| `bible-references-api-5xx` | `5XXError` ≥ 1 en 5 min | SNS `bible-references-alarms`, correo **confirmado** | ✔ nueva |
| `bible-references-api-latencia-alta` | `IntegrationLatency` **p95** > 3 s en 2 ventanas de 15 min | SNS | ✔ nueva |
| `bible-references-api-count-alto` | `Count` > **1.000** / 5 min | SNS | ✔ umbral subido desde 150 |
| `Alarma` (facturación, us-east-1) | `EstimatedCharges` ≥ 25 USD (12 USD hasta el 2026-12-11) | — | ✔ |

> **Por qué se subió el umbral de volumen.** Con el 89 % del tráfico siendo 4xx de escáneres,
> 150 peticiones en 5 minutos era un umbral que disparaba con bots y no con un problema: medía
> justo la parte ruidosa. 1.000 en 5 minutos son ~3,3 rps, un tercio del throttle del stage.
> Las dos alarmas nuevas son las accionables: un 5xx nunca lo causa un escáner, y el p95 de
> `IntegrationLatency` solo mira peticiones que llegaron a la función.

> **Corrección a `aws-architecture.md`:** ese documento dice que la suscripción al topic está
> sin confirmar. Hoy tiene ARN de suscripción real, es decir, **está confirmada**. Conviene
> actualizarlo.

**Coste:** la alarma de facturación siguió en `OK` al cerrar agosto, así que el mes terminó por
**debajo de 12 USD** — frente a los 86,45 USD de julio. ✔

> **Corrección del 2026-12-11.** Falso: agosto cerró en **45,01 USD** (`EstimatedCharges`, aún con
> ECS), y septiembre a noviembre en ~20,5. La alarma estaba en `OK` porque `EstimatedCharges`
> vuelve a 0 el día 1 de cada mes: mirar su estado después del cierre no dice nada del mes
> cerrado. El dato fiable es el máximo de `EstimatedCharges` dentro del mes.

---

## 11. Restricciones de arquitectura

### 11.1 Impuestas desde fuera

| Restricción | Detalle | Consecuencia | |
|---|---|---|---|
| Región | `mx-central-1` | Sin Function URLs ni HTTP API: obliga a REST API y payload v1 | ✔ |
| Plan de CloudFront | Gratuito | **Sin logs de acceso**, por las dos vías | ✔ |
| Presupuesto | Alarma a 25 USD/mes y presupuesto `one dollar` de 25 USD con aviso al 80 % (hasta el 2026-12-11: 12 y 15 USD) | Condiciona el apagado nocturno y el tamaño de RDS | ✔ |
| DNS | Gestionado **fuera de AWS** | No hay hosted zone en Route 53 | ✔ |

### 11.2 Límites duros de la plataforma

| Límite | Valor | Al superarlo | Margen | |
|---|---|---|---|---|
| Payload de invocación síncrona | 6 MB | 502 y se lleva por delante el entorno | `MAX_SEARCH_LIMIT` acota a ~2,8 MB | ✔ |
| Timeout de la función | 30 s | 504 | Amplio | ✔ |
| Concurrencia reservada | 12 | `Throttles` → 500 | Sin dato de uso real | ✔ |
| Trigramas | 3 caracteres | Búsquedas de 1–2 letras no usan índice | Inevitable | ✔ |

### 11.3 Decisiones tomadas que no se renegocian

| Decisión | Motivo | Fecha | Reversible si… | |
|---|---|---|---|---|
| Apagado nocturno de RDS | Coste; sin usuarios de noche | 2026-08-13 | Aparecen usuarios en otra franja | ✔ |
| Borrado del ALB | 28,3 USD/mes en fontanería sin tráfico medible | 2026-08-15 | Se vuelve a ECS | ✔ |
| Arquitectura x86, no ARM64 | Con Spot el ahorro caía a ~1,44 USD/mes y arrastraba QEMU al pipeline | 2026-08-13 | — | ✔ |
| Caffeine en vez de caché distribuida | Una sola instancia lógica; multicast no funciona en VPC | 2026-08-13 | — | ✔ |

### 11.4 Restricciones de operación

**La sección más determinante de todo el documento.**

| Campo | Valor | Consecuencia | |
|---|---|---|---|
| Personas operando | 1 | Cualquier diseño que exija guardia es inviable | ✔ |
| Guardia | Ninguna | Una caída nocturna se descubre por la mañana | ✔ |
| Despliegue | **GitHub Actions** (`deploy-lambda.yml`) en cada push a `main`, desde el 2026-12-11; hasta la 26, a mano desde el portátil | Publica, prueba con el health check y mueve `live`; si la prueba por el alias falla, vuelve a la anterior. Primera publicación: la 27 | ✔ |
| Vuelta atrás | `update-alias` de `live` a la **26** (o la 25, la 24) | Inmediata (sirve la 27 desde el 2026-12-11; 13–23 borradas, las últimas el 2026-11-26). No deja diferencias en Terraform | ✔ |
| Infraestructura como código | Terraform **con state en S3** desde el 2026-12-11 para la función, API Gateway, WAF regional y alarmas (`infra/`), y lo común de la cuenta (`aws-platform/`) | `terraform plan` sin cambios verificado el 2026-12-11. RDS, red, CloudFront y schedules siguen fuera | ✔ |
| Migraciones de esquema | **Ninguna herramienta.** `ddl-auto: none`, sin Flyway | Los cambios se aplican a mano, en orden, desde `docs/sql/` | ✔ |
| Código en producción | **Versionado** desde el 2026-12-11: la 27 se construyó en GitHub Actions desde el commit `4d6e2c1` (descripción de la versión) | Hasta la 26 se construía del árbol local | ✔ |

### 11.5 Dependencias externas

| Dependencia | Criticidad | Si cae | |
|---|---|---|---|
| CloudFront | Alta | Sin servicio | ✔ |
| API Gateway REST | Alta | Sin API | ✔ |
| RDS PostgreSQL | Alta | 500 en ~5 s | ✔ |
| Registro DNS externo | Alta | Sin resolución del dominio | ✔ |

---

## 12. Compromisos aceptados

| Se prioriza | Se sacrifica | Motivo | Fecha | Revisar si… |
|---|---|---|---|---|
| Coste | Disponibilidad 24×7 | Sin usuarios de noche | 2026-08-13 | Aparecen usuarios en otra franja |
| Coste | Observabilidad (logs del CDN) | El plan gratuito no los permite | — | Hace falta atribuir tráfico |
| Coste | Resiliencia multi-AZ | Single-AZ en `db.t4g.micro` | — | El servicio deja de ser prescindible unas horas |
| Simplicidad | Despliegue reproducible | Publicación manual, sin IaC con estado | — | **Resuelto el 2026-12-11**: IaC con state y despliegue desde GitHub Actions |
| Latencia en frío | Coste de calentamiento | Ventana de *keep-warm* más corta que la de RDS | — | Molesten los 3 s en las franjas de borde |

---

## 13. Supuestos y riesgos

| Supuesto | Si es falso | Cómo se comprobaría |
|---|---|---|
| No hay usuarios entre 22:00 y 10:00 | Se les está negando el servicio sin saberlo | Requiere logs de acceso: hoy no se puede |
| El tráfico está muy por debajo de los límites | Los rechazos serían invisibles | `Throttles` y `4XXError` del stage |
| El texto bíblico no cambia | El TTL de 24 h sería excesivo | — |

| Riesgo | Impacto | Mitigación |
|---|---|---|
| **El código de producción solo existe en el portátil** | Pérdida total de la capacidad de reconstruir | **Resuelto el 2026-12-11**: la 27 sale del commit `4d6e2c1`, construida por GitHub Actions |
| Terraform sin estado adoptado | Reconstrucción manual desde documentación | **Mitigado el 2026-12-11** para el camino de la Lambda (`infra/`); RDS, red y CloudFront siguen dependiendo de los runbooks |
| Contraseña de RDS sin rotar | Credencial posiblemente expuesta en el pasado | Ninguna hoy |
| Sin restauración probada | El RPO de 7 días es una suposición | Ninguna hoy |

---

## 14. Criterios de aceptación

| # | Requisito | Umbral | Verificación | Estado |
|---|---|---|---|---|
| NFR-01 | La API responde dentro de la ventana de servicio | 2xx | `curl` con `X-Client-Origin` | ✔ Cumple (2026-09-01) |
| NFR-02 | La búsqueda no supera el payload de Lambda | < 6 MB | `MAX_SEARCH_LIMIT` = 2.000 | ✔ Cumple |
| NFR-03 | La búsqueda usa índice | `Bitmap Index Scan` | `docs/sql/03-explain.sql` | ✔ Cumple (2026-09-01) |
| NFR-04 | El origen no es alcanzable sin el secreto del borde | 403 | Petición directa a la URL de ejecución | ✔ Cumple |
| NFR-05 | La base de datos no es alcanzable desde internet | Sin IP pública | `describe-db-instances` | ✔ Cumple |
| NFR-06 | Existe versión anterior para vuelta atrás | ≥ 1 | `list-versions-by-function` | ✔ Cumple desde el 2026-12-02: existen la 24, la 25 y la 26 (sirve la 27, 2026-12-11) |
| NFR-07 | Coste mensual bajo el umbral | < 25 USD (12 USD hasta el 2026-12-11) | Alarma de facturación y presupuesto | ✔ Cumple: 20,21 / 20,49 / 20,57 USD (sep–nov); previsión de diciembre 18,95 USD. Con el umbral anterior de 12 USD **incumplía desde septiembre**; corrección: «Cumple (agosto)» era falso, agosto fueron 45,01 USD (aún con ECS) |
| NFR-08 | Latencia p95 del backend | ▷ 2,5 s | `IntegrationLatency`: **2.467 ms** (2026-09-01); **3.560 ms** (2026-11-05 → 12-05, n = 480) | ✖ Incumple en la última ventana completa |
| NFR-08b | Latencia p95 **por endpoint** | ▷ Por definir | Access log del stage, desde el 2026-09-01 | ✔ Instrumentado; falta acordar umbral |
| NFR-09 | Disponibilidad dentro de la ventana | ▷ Por definir | `Count` − `5XXError` | ✖ Sin panel |
| NFR-10 | Copia restaurable | Restauración probada | Restauración a instancia temporal | ✖ Nunca probada |
| NFR-11 | Código de producción reconstruible | Artefacto trazable a una fuente | — | ✖ **Incumple** |
| NFR-12 | Secretos rotados | ≤ 12 meses | — | ✖ Incumple: contraseña de RDS |

---

## 15. Registro de cambios

| Fecha | Cambio | Motivo |
|---|---|---|
| 2026-09-01 | Primera instancia de la plantilla, con el estado real verificado contra la API de AWS | Tener línea base antes de acordar objetivos |
| 2026-09-01 | Percentiles reales de CloudWatch; ventana fijada; corregidos el p95 del backend (539 ms → 2.467 ms) y unos 404 inexistentes; access logging del stage activado; alarmas rehechas | Los primeros números mezclaban ventanas y una tabulación errónea inventó estados que no existían |
| 2026-10-20 | Vuelta atrás y NFR-06 apuntan a la 16 (sirve la 17; 13–15 borradas); tope de apariciones del detalle Strong en §4; la copia en S3 del artefacto caduca a los 30 días | Las versiones citadas ya no existían. **Solo se tocaron esas filas**: el resto del documento sigue describiendo el estado del 2026-09-01 |
| 2026-11-22 | Vuelta atrás y NFR-06 apuntan a la 17 (sirve la 18) | Publicada la 18. Solo se tocaron esas filas |
| 2026-11-26 | Vuelta atrás y NFR-06 apuntan a la 18 (sirve la 19); 16 y 17 borradas | Publicada la 19. Solo se tocaron esas filas |
| 2026-11-26 | Vuelta atrás y NFR-06 apuntan a la 20 (sirve la 21); 18 y 19 borradas | Publicadas la 20 y la 21 el mismo día (umbral de traducciones al 5 % y luego al 3 %). Solo se tocaron esas filas |
| 2026-11-26 | Vuelta atrás y NFR-06 apuntan a la 21 (sirve la 22) | Publicada la 22: `keywordStatsTranslated` vuelve al top 25 sin umbral. Solo se tocaron esas filas |
| 2026-11-26 | Vuelta atrás y NFR-06 apuntan a la 22 (sirve la 23); 20 borrada | Publicada la 23: `keywordStatsTranslated` pasa a top 40. Solo se tocaron esas filas |
| 2026-11-26 | Sin versión de vuelta atrás; NFR-06 pasa a incumplir | Publicada la 24 (`keywordStatsTranslated` top 50) y borradas 21–23 a petición del usuario. Solo se tocaron esas filas |
| 2026-12-01 | §7: la lista de capítulos cacheables pasa de `config.VerseCacheCondition` a `model.ChapterRef` | Refactor de la regla 1 (el servicio dependía de `config` vía `T(...)` en SpEL). Misma lista y mismo formato de clave; publicado en la **25** (2026-12-02). Solo se tocó esa fila |
| 2026-12-01 | §7: la lista de códigos Strong cacheables pasa de `config.WordCacheCondition` a `model.StrongCode.isPopular()` | Mismo refactor (el servicio dependía de `config` vía `@wordCacheCondition` en SpEL). Misma lista; un código en minúsculas (`h430`) ahora también sale cacheable hacia CloudFront. Un código mal formado sigue dando 404. Publicado en la **25** (2026-12-02). Solo se tocó esa fila |
| 2026-12-02 | Vuelta atrás y NFR-06 apuntan a la 24 (sirve la 25); NFR-06 vuelve a cumplir. §7: CloudFront no cachea `/api/*` | Publicada la 25: refactor de caché (`ChapterRef`, `BibleEdition`, `StrongCode.isPopular()` en lugar de `VerseCacheCondition`/`WordCacheCondition`), sin cambio funcional. Al verificarla, `get-distribution-config` mostró `Managed-CachingDisabled` en `/api/*` y peticiones repetidas salen `Miss`: la fila de CloudFront y el párrafo de `no-store` describían una caché que no existe (corregidos también en `CLAUDE.md`). Solo se tocaron esas filas y ese párrafo |
| 2026-12-02 | §7: la clave de `strongDetails` pasa de cadena concatenada con `_` a lista SpEL | Con texto libre, `("a_b","c")` y `("a","b_c")` colisionaban, y un parámetro ausente se confundía con la palabra `"null"`; tres tests nuevos en `ServiceCachingTest`. Publicado en la **26** (2026-12-02). Solo se tocó esa fila |
| 2026-12-02 | Vuelta atrás y NFR-06 apuntan a la 25 (sirve la 26) | Publicada la 26: clave de `strongDetails` como lista (sin colisiones) y tests de acierto de `strongStats`. Solo se tocaron esas filas |
| 2026-12-02 | §7: `strongDetails` pasa a `maximumSize=50` propio | Hallazgo bajo del `/nfr-review`: combinaciones reales de palabras de los códigos populares podían llenar las 500 entradas comunes (~0,7 MB cada una) y desalojar los detalles populares. Test en `ServiceCachingTest`. Publicado en la **27** (2026-12-11). Solo se tocaron esa línea y esta fila |
| 2026-12-11 | §9.5 dónde viven los secretos; §10 retención de logs de la función; §11.4 despliegue e IaC; §12 fila de despliegue reproducible; §13 riesgos de Terraform y de retención | Infraestructura de la Lambda adoptada en Terraform con state en S3, y despliegue desde GitHub Actions (`wiki/infraestructura-como-codigo.md`). Verificado ese día con `terraform plan` sin cambios y peticiones a producción. Solo se tocaron esas filas |
| 2026-12-11 | §5.3, §11.4 (vuelta atrás, código en producción) y NFR-06 apuntan a la 26 (sirve la 27); §13 riesgo del código en el portátil resuelto | Publicada la **27**, la primera desde GitHub Actions (commit `4d6e2c1`): tope propio `maximumSize=50` de `strongDetails`. El workflow pasó el health check y movió `live` a las 14:20 (CDMX); verificado con `get-alias` y peticiones por CloudFront en 200. No se borró ninguna versión. Solo se tocaron esas filas |
| 2026-12-11 | Semáforo nuevo antes de §1; §2 ventana excluida; NFR-07 y NFR-08 pasan a incumplir | Revisión del comportamiento real frente a lo normal y a los límites. NFR-07 estaba mal desde agosto. La fila de memoria se corrigió a swap tras investigar el episodio del 2026-11-22. Solo se tocaron esas filas |
| 2026-12-11 | NFR-07, §11 y semáforo: umbral de coste de 12 a 25 USD; alarma `Alarma` y presupuesto `one dollar` cambiados en AWS | El gasto real es ~20,5 USD/mes desde septiembre (RDS ~13, WAF regional ~6,8). Decisión del usuario. Solo se tocaron esas filas |
| 2026-12-11 | §3.3, §5.1, §6 y §13: ventana de servicio de 07:40–23:10 a **10:00–22:00**; presupuesto de error recalculado | Recorte de coste de RDS (~2,4 USD/mes). Solo se tocaron esas filas |
| 2026-12-22 | §9.5: los dos secretos pasan de `infra/secretos.auto.tfvars` a SSM Parameter Store | Para que GitHub Actions haga plan y apply de `infra/` (`docs/wiki/github-actions-y-terraform.md`). Solo se tocaron esas filas |
