# Infraestructura como código y despliegue desde GitHub Actions

Estado a **2026-12-11**. Cómo pasó la infraestructura de la Lambda a Terraform con state, qué
quedó dentro y fuera, y cómo se despliega el código a partir de ahora. Cierra el hallazgo 8
(«state de Terraform sin adoptar») para el camino que sirve tráfico.

## Qué hay y dónde

| Stack | Carpeta | State | Contiene |
|---|---|---|---|
| Plataforma (de la cuenta) | `proyectos_codigo/aws-platform/` (repo aparte) | `s3://gdav-tfstate-274869222183/platform/terraform.tfstate` | Bucket del state, bucket de artefactos, proveedor OIDC de GitHub, rol de CloudWatch de API Gateway y ajuste de cuenta, topic `bible-references-alarms` |
| bible-references | `infra/` | `s3://gdav-tfstate-274869222183/bible-references/terraform.tfstate` | Función, alias `live`, permiso de invocación, API Gateway REST (4 rutas, árbol de recursos, deployment, stage, throttling, logs de acceso), WAF regional y su asociación, 3 alarmas, logs de la función, rol de despliegue de GitHub |

El módulo de `infra/modules/lambda-api` es una **copia** del de la plantilla `new-microservice`
del toolkit. Las mejoras genéricas se hacen allí y se vuelven a copiar; no se actualiza solo.

**Sin imagen de contenedor.** La Lambda se despliega como JAR: `Dockerfile`, `.dockerignore` y
`task-definition.json`, restos de ECS, se borraron el 2026-12-11.

**El antiguo `terraform/` está obsoleto.** Describe ECS y el ALB (borrado el 2026-08-15) y nunca
tuvo state. Se conserva como referencia de la configuración de ECS, RDS, CloudFront y los
security groups, que todavía no están en ningún stack.

> **Corrección 2026-12-22.** `terraform/` se borró: no se ejecutaba y RDS, la red y CloudFront ya
> constan en `aws-architecture.md`. Para un servicio nuevo, los módulos por destino (Lambda o ECS
> con ALB) los genera la skill `new-microservice`. El código antiguo sigue en el historial de git:
> `git show f1d95e9:terraform/rds.tf`.

## Cómo se adoptó

Con bloques `import` (`infra/imports.tf`, `aws-platform/imports.tf`) y `terraform plan` hasta que
no proponía recrear nada. Inventario previo, solo lectura, el 2026-12-11. Resultado:

| Stack | Importados | Creados | Cambiados |
|---|---|---|---|
| Plataforma | 9 | 8: bucket del state (con versionado, cifrado, bloqueo público, propiedad, ciclo de vida y política de solo TLS) y proveedor OIDC | 0 |
| bible-references | 32 | 3: rol y política de despliegue, deployment `ufgy9r` | 3: retención del log de la función (nunca → 14 días); el stage pasa a `ufgy9r`; la función solo marca sus variables como `sensitive`, sin cambiar ningún valor |

El deployment `4p6eyj` se borró: el módulo vuelve a desplegar automáticamente cuando cambian las
rutas (`triggers`), y el deployment importado no tenía esa marca. **El primer `apply` falló en ese
borrado** con `BadRequestException: Active stages pointing to this deployment must be moved or
deleted`: Terraform lo pidió justo después de mover el stage y AWS aún no lo había registrado.
Un segundo `apply` lo borró. Producción no se vio afectada: el stage ya apuntaba a `ufgy9r`.

Verificado después del `apply`: capítulo por CloudFront en **200**; directo a API Gateway sin
cabecera en **403** del filtro; `/api/banner` en `Missing Authentication Token`.

## Decisiones

**Frontera entre Terraform y el despliegue.** Terraform gestiona la configuración; el código, las
versiones publicadas y a qué versión apunta `live` los gestiona el despliegue. Por eso el módulo
ignora `s3_key`, `source_code_hash` y la versión del alias. Consecuencia práctica: **un
`update-alias` a mano para volver atrás no deja a Terraform con diferencias**.

Descartado: que Terraform publique versiones. Mezcla un release de código con cambios de
infraestructura y complica la vuelta atrás.

**Secretos.** La contraseña de RDS y `X-Origin-Verify` siguen como variables de entorno de la
función, ahora pasadas como variables `sensitive` desde `infra/secretos.auto.tfvars` (ignorado
por git). **Quedan en el state**, en S3 cifrado y privado. Descartado: Secrets Manager leído al
arrancar, porque la Lambda está en una VPC sin NAT y exigiría un VPC endpoint (~7–15 USD/mes)
además de cambiar el código. Reabrir si aparece un segundo servicio con secretos o se rota la
contraseña de RDS.

> **Corrección 2026-12-22.** Ya no salen de `secretos.auto.tfvars`: están en SSM Parameter Store
> (`/bible-references/lambda/*`) y `infra/main.tf` los lee con `data "aws_ssm_parameter"`, para que
> GitHub Actions pueda planificar y aplicar. Siguen en el state. Ver
> [`github-actions-y-terraform.md`](github-actions-y-terraform.md).

**Retención de logs.** 14 días para la función, como los de acceso del stage. Los logs de más
de 14 días se borraron al aplicar.

**Rutas.** Son la variable `routes` de `infra/main.tf`. El módulo no admite `{proxy+}`.

## Despliegue del código: GitHub Actions

`.github/workflows/deploy-lambda.yml` sustituye a `aws-dep.yml`, que desplegaba a ECS
(`desiredCount 0`) con claves IAM permanentes guardadas como secretos del repositorio.

En cada push a `main`: `mvn verify` y después `.github/scripts/deploy-lambda.sh`, que:
1. Sube el JAR a `s3://bible-references-lambda-artifacts-274869222183/bible-references/<commit>.jar`.
2. Actualiza el código, publica la versión con el commit como descripción y espera a que termine
   el snapshot de SnapStart.
3. Invoca la versión nueva con un evento de API Gateway contra `/actuator/health`, que incluye la
   comprobación de la base. Esa ruta no está publicada en API Gateway; solo se alcanza así.
   Probado el 2026-12-11 contra `live`: 200 con `db: UP`.
4. Mueve `live`, vuelve a probar por el alias y, si falla, devuelve el alias a la versión anterior.

Propio de este servicio: sin migración (`MIGRATE=false`, el esquema cambia con `docs/sql/` a
mano, **antes** de hacer push del código que lo necesita) y sin borrar versiones
(`KEEP_VERSIONS=0`, porque borrar es irreversible y solo se hace a petición). De noche RDS está
apagado: un despliegue entonces falla en el paso 3 sin mover el alias.

Autenticación por OIDC con el rol `bible-references-github-deploy`. Solo lo puede asumir
`repo:gdav4610/bible-references:environment:production`, y solo puede subir y leer JARs bajo
`bible-references/` y publicar, invocar, mover el alias y borrar versiones de la función
`bible-references`.

**Primer despliegue: 2026-12-11.** El push del commit `4d6e2c1` publicó la **27** (el commit es la
descripción de la versión y el nombre del JAR en S3), pasó el health check y movió `live` a las
14:20:41 (CDMX), según CloudTrail. Desde entonces lo que sirve producción sale de un commit, no del
árbol local. Verificado con `get-alias` y peticiones por CloudFront en 200.

> **Hecho el 2026-12-11.** Los secretos `AWS_ACCESS_KEY_ID` y `AWS_SECRET_ACCESS_KEY` se quitaron
> del repositorio, y la clave del usuario IAM `github-actions-biblia` (la de `aws-dep.yml`: último
> uso 2026-11-25, servicio ECS) quedó **Inactive**. Es reversible con `aws iam update-access-key
> --status Active`. Borrar la clave y el usuario cuando nadie la eche de menos.

## Cómo se verifica

```powershell
cd infra;            terraform plan    # "No changes": AWS coincide con el código
cd ../aws-platform;  terraform plan
aws s3 ls s3://gdav-tfstate-274869222183 --recursive    # platform/ y bible-references/
```

Un cambio hecho a mano en la consola aparece como diferencia en el siguiente `plan`. **Desde el
2026-12-11, los cambios en lo que gestionan estos stacks se hacen en el código y con `apply`**,
no por CLI.

> **Corrección 2026-12-22.** El `apply` de `infra/` ya no se hace desde local: va por PR y lo
> aplica `terraform.yml` tras aprobar el environment `infra`
> ([`github-actions-y-terraform.md`](github-actions-y-terraform.md)). `aws-platform/` sigue a mano.

## Fuera de Terraform todavía

| Recurso | Dónde está descrito |
|---|---|
| Rol de la Lambda, VPC, subredes y security groups | `aws-architecture.md`; IDs fijos en `infra/main.tf` |
| RDS `database-2` | `aws-architecture.md`; `terraform/rds.tf` (borrado, en git `f1d95e9`) |
| CloudFront, su WAF y la función del SPA | `aws-architecture.md`, `rate-limiting-lambda.md` |
| Schedules (RDS, keep-warm, mantenimiento) | `aws-architecture.md` |
| Suscripción de correo del topic | A mano: se confirma desde el email |

Irán a la capa de plataforma. Hasta entonces, sus runbooks siguen siendo la única forma de
reconstruirlos.
