# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Comandos
No hay `mvnw`: usar `mvn` del PATH, sin pipes (ocultan el exit code).

- Todos los tests: `mvn -q test`
- Una clase: `mvn -q test -Dtest=StrongServiceTest`
- JAR para Lambda: `mvn clean package -Plambda` → `target/bible-references-lambda.jar`. El `clean` es
  obligatorio: sin él puede empaquetar el JAR de Boot anterior, donde Lambda no encuentra las clases
- `BibleSearchPostgresTest` necesita Docker en marcha; sin él **se omite sin fallar**. Arrancarlo
  antes de cambiar `SearchRepository` o `docs/sql/`.

## Spec-driven Development
- **Antes de escribir, modificar o revisar Java, carga la skill `spring-nfr:spring-conventions`**:
  contiene las convenciones de código y las reglas 1 a 8 que cita `ArchitectureTest`.
- **No proponer** puertos y adaptadores, casos de uso, duplicar `model` en DTO y dominio, un módulo
  Maven por capa ni interfaces por todo: API de solo lectura con un único consumidor. Se reabre si
  aparece un segundo consumidor, escrituras con invariantes, otro almacén de datos u otra persona
  tocando el código (`docs/wiki/diseno-en-capas-y-clean-architecture.md`).
- Procedural topics (pom.xml, Dockerfile/health checks, CDN/origin exposure, NFR document upkeep,
  ArchUnit, load tests, NFR review) live in the `gdav-toolkit` plugins (see `.claude/settings.json`)
  and load on demand. Project-only procedures stay in `.claude/skills/`.

## Restricciones de producción que afectan al código
Extracto de `docs/non-functional-requirements.md` (no se importa: es estado medido, no reglas;
consultarlo por secciones vía la skill `nfr-document`).

- **Todo endpoint nuevo exige declarar su ruta en API Gateway**; si no, producción responde
  `Missing Authentication Token` aunque el código sea correcto.
- **Respuesta < 6 MB** (límite de invocación síncrona de Lambda): toda colección devuelta
  lleva tope (`IBibleService.MAX_SEARCH_LIMIT`, `IStrongService.MAX_DETAIL_KEYWORDS`).
- **CloudFront no cachea `/api/*`** (`Managed-CachingDisabled`, comprobado el 2026-12-02): el
  `Cache-Control: public` solo lo aprovecha el navegador, y toda petición llega a la Lambda.
  Aun así, un endpoint cuya respuesta dependa de query params sigue emitiendo `no-store`: si
  algún día se activa la caché con la política gestionada habitual (`CachingOptimized`), su
  clave no lleva query strings y serviría la respuesta de una petición a otra.
- **Solo lectura**: todo es `GET`, `@Transactional(readOnly = true)`; la caché envuelve a la
  transacción (`@EnableCaching(order = HIGHEST_PRECEDENCE)`). Lo cacheable lo deciden
  `ChapterRef.isCacheable()` y `StrongCode.isPopular()`, ambos en `model`.
- **Fallar rápido si RDS no responde** (RDS se apaga de noche): no subir los timeouts de
  Hikari/pgjdbc de `application.yaml`.
- **Arranque = snapshot de SnapStart**: cada bean o inicialización eager añadida se paga en
  cada restauración.
- **Sin herramienta de migraciones** (`ddl-auto: none`, sin Flyway): los cambios de esquema
  van como scripts numerados en `docs/sql/` y se aplican a mano.
