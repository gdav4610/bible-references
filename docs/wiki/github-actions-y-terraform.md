# GitHub Actions y Terraform: ramas, plan en PR y apply aprobado

Estado a **2026-12-22**. Complementa a [`infraestructura-como-codigo.md`](infraestructura-como-codigo.md),
que cuenta qué gestiona cada stack y cómo se adoptó. Esta página cuenta **quién** aplica y **cómo**
llega un cambio a producción cuando hay más de una persona en el equipo.

## Resumen

| Qué | Quién lo hace | Con qué identidad |
|---|---|---|
| Código (JAR, versión publicada, alias `live`) | `deploy-lambda.yml`, en cada push a `main` | `bible-references-github-deploy` (environment `production`) |
| `terraform plan` de `infra/` | `terraform.yml`, en cada PR y en cada push a `main` | `terraform-ci-bible-references-plan` (solo lectura) |
| `terraform apply` de `infra/` | `terraform.yml`, tras aprobar el environment `infra` | `terraform-ci-bible-references-apply` |
| Capa de plataforma (`aws-platform/`), roles de CI incluidos | Una persona con permisos de administrador, a mano | Credenciales propias |
| Tests | `ci.yml` en cada PR; `deploy-lambda.yml` los repite en `main` | — |

## Ramas: trunk-based, sin rama de integración

Todo cambio entra por una rama corta (`feature/…`, `fix/…`) y un PR a `main`. **`main` es lo que
está en producción**: el merge despliega el código y, si cambia `infra/`, propone el apply.

Descartado: una rama de integración (`develop`). Solo sirve si detrás tiene un entorno propio
(`develop` → staging, `main` → producción). Aquí hay un único entorno, así que `develop` sería un
segundo merge sin nada que lo pruebe. **Reabrir si aparece un entorno de staging**: entonces
`develop` (o mejor, el mismo `main` con un environment `staging` antes de `production`).

Primera rama con este flujo: `feature/terraform-en-ci` (commits `2774b6c` y `26ba647`).

## El flujo de un cambio en `infra/`

1. Rama + cambio en `infra/` + PR.
2. `terraform.yml` (job `plan`): `fmt -check`, `init -lockfile=readonly`, `validate` y `plan` con el
   rol de solo lectura. El plan completo queda como comentario del PR (uno solo, que se actualiza
   en cada push) y el resumen, en el *summary* del job.
3. Revisión. Con CODEOWNERS (`.github/CODEOWNERS`), un PR que toca `infra/`, `.github/` o `docs/sql/`
   necesita la aprobación de su dueño.
4. Merge. En `main` se vuelve a planificar; si hay cambios (`-detailed-exitcode` = 2), el job
   `apply` queda **esperando la aprobación del environment `infra`**. Sin cambios, no pide nada.
5. Al aprobar, el job vuelve a planificar en el mismo runner y aplica ese plan.

**Por qué el apply vuelve a planificar en vez de reutilizar el plan del PR.** El fichero del plan
lleva los secretos en claro, y en un repositorio público los artefactos los puede descargar
cualquiera. Lo que se aprueba es el plan del PR. Si entre el merge y la aprobación alguien cambia
AWS a mano, el apply aplica el plan nuevo. Para verlo, el *summary* del job `plan` de `main`
muestra qué se va a aplicar antes de aprobar.

**Orden con el código.** Una ruta nueva tiene que existir en API Gateway antes de que el código la
use (si no, `Missing Authentication Token`). `terraform.yml` y `deploy-lambda.yml` corren en
paralelo en el mismo merge, así que **la ruta va en un PR propio que se aplica primero**, y el
código en otro después. Lo mismo para `docs/sql/`: el script se aplica antes del merge del código.

**Qué no despliega el código.** `deploy-lambda.yml` ignora los pushes que solo tocan `infra/`,
`docs/`, `*.md`, `terraform.yml`, `ci.yml` o `CODEOWNERS`. Así un cambio de infraestructura no
publica una versión nueva de la función sin necesidad.

## Roles: en la plataforma, no en el servicio

Los dos roles de Terraform se crean en `aws-platform/terraform_ci.tf` (variable `terraform_ci`) y
no en `infra/`. Si el rol de apply se declarase en el stack que aplica, podría ampliarse sus propios
permisos. Aplicado el 2026-12-22: 2 roles y 3 políticas, sin cambios en el resto de la plataforma.

| Rol | Lo asume | Puede |
|---|---|---|
| `terraform-ci-bible-references-plan` | `repo:gdav4610/bible-references:pull_request` y `…:ref:refs/heads/main` | Leer el state (`bible-references/*` y `platform/terraform.tfstate`), escribir y borrar solo el `.tflock`, leer `/bible-references/*` de SSM, leer función, API Gateway, WAF, logs, alarmas y roles `bible-references-*` |
| `terraform-ci-bible-references-apply` | Solo `repo:gdav4610/bible-references:environment:infra` | Lo anterior + escribir el state, `lambda:*` sobre `bible-references*`, `apigateway:*`, `wafv2:*` sobre `bible-references-*`, logs y alarmas del servicio, IAM sobre `role/bible-references-*`, `iam:PassRole` sobre `bible-references-lambda-role` |

Los nombres empiezan por `terraform-ci-` para que no entren en el comodín `role/bible-references-*`:
el apply no puede modificar ninguno de los dos roles de CI. Comprobado con
`aws iam simulate-principal-policy` el 2026-12-22:

| Rol | Acción | Resultado |
|---|---|---|
| plan | `s3:GetObject` del state | allowed |
| plan | `s3:PutObject` del state | implicitDeny |
| plan | `lambda:UpdateFunctionConfiguration` | implicitDeny |
| apply | `lambda:UpdateFunctionConfiguration` en `bible-references` | allowed |
| apply | la misma en otra función | implicitDeny |
| apply | `iam:PutRolePolicy` en `bible-references-github-deploy` | allowed |
| apply | `iam:PutRolePolicy` en `terraform-ci-bible-references-apply` | implicitDeny |

Descartado: `ReadOnlyAccess` para el plan, que lee todos los buckets de la cuenta (el state de otros
servicios incluido) y todas las funciones con sus variables de entorno. Descartado también
`PowerUserAccess` para el apply, que puede borrar RDS o cualquier otro recurso de la cuenta.

**Límite conocido.** `apigateway:*` y la lectura de WAF van sobre `*`, porque las API se
identifican por ID y no por nombre. El rol de apply puede tocar `bible-references-lambda-role`
(entra en el comodín), aunque `infra/` no lo gestiona.

## Secretos: SSM Parameter Store

`SPRING_DATASOURCE_PASSWORD` y `ORIGIN_VERIFY_SECRET` están desde el 2026-12-22 en
`/bible-references/lambda/<VARIABLE>` (SecureString, clave `aws/ssm`). `infra/main.tf` los lee con
`data "aws_ssm_parameter"`. `secretos.auto.tfvars` ya no hace falta. Se comprobó, comparando el
SHA-256, que los valores de SSM coinciden con los de la función.

Por qué SSM y no secretos de GitHub: el valor no sale de AWS, el plan local y el de Actions son el
mismo, y rotar la contraseña de RDS es `aws ssm put-parameter --overwrite` + PR que dispare un apply.
Un servicio nuevo crea sus parámetros a mano antes del primer plan.

**Siguen en el state.** Son variables de entorno de la función, así que cualquiera que pueda leer el
state (el rol de plan, y por tanto quien abra un PR con un workflow modificado) puede leerlos. Lo
cierran la revisión obligatoria y CODEOWNERS sobre `.github/`, no IAM. Lo que lo resolvería de verdad
es que la función lea el secreto en tiempo de ejecución; queda descartado por lo mismo que en
`infraestructura-como-codigo.md` (VPC sin NAT).

El primer plan con SSM mostró `1 to change` en `aws_lambda_function.this` sin ningún atributo
distinto. Es un cambio en la marca de `sensitive`, no en los valores. Se dejó para que sea el primer
apply del pipeline: prueba el rol de apply con un cambio que no altera nada.

## Configuración en GitHub (no está en el código)

- Variables del repositorio: `AWS_REGION=mx-central-1`, `AWS_TF_PLAN_ROLE_ARN`.
- Environment `infra`: *Required reviewers*, *Deployment branches* = solo `main`, variable
  `AWS_TF_APPLY_ROLE_ARN`. El environment `production` también debería limitarse a `main`.
- Protección de `main` (ruleset): PR obligatorio con 1 aprobación, *Require review from Code
  Owners*, checks requeridos `plan` (Terraform) y `verify` (CI), rama al día antes del merge, sin
  push directo ni force push.

Los ARN salen de `terraform output terraform_ci_roles` en `aws-platform/`.

**Con una sola persona**, la aprobación obligatoria bloquea, porque el autor no puede aprobar su
propio PR. Hasta que haya un segundo revisor, la regla debe permitir el *bypass* al administrador
o no exigir aprobaciones. Los checks sí se pueden exigir desde ya.

## Cómo se verifica

- Un PR cualquiera muestra los checks `plan` y `verify`, y un comentario `terraform plan (infra/)`.
- `terraform plan` en `infra/` desde local sigue dando el mismo resultado que el del PR.
- En CloudTrail, los cambios en `bible-references*` vienen de la sesión
  `terraform-ci-bible-references-apply` o de `bible-references-github-deploy`, no de un usuario IAM.
- `aws iam simulate-principal-policy` con las acciones de la tabla de arriba.
