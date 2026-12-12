---
name: lambda-release-docs
description: Qué actualizar en docs/non-functional-requirements.md al publicar o borrar una versión de la función Lambda bible-references (vuelta atrás, NFR-06, registro de cambios). Úsala justo después de publicar una versión nueva (a mano o con el workflow deploy-lambda de GitHub Actions) o de borrar versiones antiguas con aws lambda delete-function --qualifier.
---

# Documentar una publicación de la Lambda

Complementa a la skill `nfr-docs:nfr-document` (reglas generales del documento). Esto es lo
propio de este proyecto.

## 0. Si publicó GitHub Actions

El workflow `deploy-lambda.yml` no toca la documentación. Su resumen indica la versión publicada,
el commit (también es la descripción de la versión) y la versión anterior. Si su prueba falló
por el alias, **ya devolvió `live`** a la anterior: comprobar el paso 1 antes de escribir nada, y
anotar en §15 una versión publicada que no llegó a servir. No borra versiones (`KEEP_VERSIONS=0`).

## 1. Comprobar el estado real, no el recordado

```bash
aws lambda list-versions-by-function --function-name bible-references \
  --query 'Versions[].Version' --output text
aws lambda get-alias --function-name bible-references --name live --query FunctionVersion
```

La versión que sirve es la del alias; las «anteriores disponibles» son las que lista la primera
orden, menos `$LATEST` y la que sirve.

## 2. Actualizar a la vez, y solo esto

- **§5.3** fila *Despliegue defectuoso* y **§11.4** fila *Vuelta atrás*: versión que sirve,
  versión anterior disponible (o «ninguna») y versiones borradas con su fecha.
- **§14 `NFR-06`**: cumple si existe ≥ 1 versión anterior; si no, ✖ **Incumple** con la fecha.
- **§15**: una fila nueva con la versión publicada, el **motivo funcional** del cambio y
  «Solo se tocaron esas filas».
- Si el cambio publicado tenía filas de §15 marcadas «**no publicado aún**», cambiarlas por la
  versión en que salió.

## 3. Recordatorios

- La regla `expirar-artefactos-antiguos` borra el bucket de artefactos a los 30 días: la copia
  que perdura de cada versión es la propia versión publicada de la Lambda (§8).
- Volver atrás con `update-alias` a mano no deja diferencias en Terraform: `infra/` ignora a qué
  versión apunta `live`.
- Borrar versiones a petición del usuario es legítimo, pero cada borrado puede dejar NFR-06 en
  incumplimiento: decirlo antes de ejecutar.
