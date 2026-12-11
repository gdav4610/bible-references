#!/usr/bin/env bash
# Despliega el JAR en Lambda: migra, publica versión, la prueba, mueve el alias y, si la prueba a
# través del alias falla, lo devuelve a la versión anterior. Lo invoca deploy-lambda.yml.
#
# Variables: FUNCTION (nombre), ARTIFACTS_BUCKET, JAR (ruta local), REVISION (sha del commit),
#            ALIAS (por defecto live), KEEP_VERSIONS (por defecto 3; 0 = no borrar ninguna),
#            MIGRATE (true/false).
set -euo pipefail

ALIAS="${ALIAS:-live}"
KEEP_VERSIONS="${KEEP_VERSIONS:-3}"
MIGRATE="${MIGRATE:-true}"
KEY="${FUNCTION}/${REVISION}.jar"
WORK="$(mktemp -d)"

log() { echo "::group::$*" >&2; }
end() { echo "::endgroup::" >&2; }

# Invoca la función y falla si devuelve error de función (excepción) o el payload no cumple $2.
invoke() {
  local target="$1" payload="$2" out="$WORK/out.json" meta
  meta=$(aws lambda invoke --function-name "$target" --cli-binary-format raw-in-base64-out \
    --payload "$payload" --query 'FunctionError' --output text "$out")
  echo "$out"
  [[ "$meta" == "None" ]] || { echo "La invocación de $target falló: $(cat "$out")" >&2; return 1; }
}

# Evento de API Gateway REST (payload 1.0) contra el health check: comprueba que Spring arranca y
# que llega a la base. /actuator/health no está publicado en API Gateway: solo se alcanza así.
HEALTH_EVENT='{"resource":"/{proxy+}","path":"/actuator/health","httpMethod":"GET","headers":{},
"multiValueHeaders":{},"requestContext":{"resourcePath":"/{proxy+}","httpMethod":"GET",
"path":"/actuator/health","stage":"deploy-check","identity":{"sourceIp":"127.0.0.1"},
"protocol":"HTTP/1.1"},"body":null,"isBase64Encoded":false}'

healthy() {
  local out
  out=$(invoke "$1" "$HEALTH_EVENT") || return 1
  grep -q '"statusCode":200' "$out" || { echo "Health check de $1 no es 200: $(cat "$out")" >&2; return 1; }
}

log "Subir s3://${ARTIFACTS_BUCKET}/${KEY}"
aws s3 cp "$JAR" "s3://${ARTIFACTS_BUCKET}/${KEY}" --only-show-errors
end

if [[ "$MIGRATE" == "true" ]]; then
  log "Migrar con ${FUNCTION}-migrate"
  aws lambda update-function-code --function-name "${FUNCTION}-migrate" \
    --s3-bucket "$ARTIFACTS_BUCKET" --s3-key "$KEY" --query 'LastUpdateStatus' --output text
  aws lambda wait function-updated-v2 --function-name "${FUNCTION}-migrate"
  cat "$(invoke "${FUNCTION}-migrate" '{}')"; echo
  end
fi

log "Publicar versión"
aws lambda update-function-code --function-name "$FUNCTION" \
  --s3-bucket "$ARTIFACTS_BUCKET" --s3-key "$KEY" --query 'LastUpdateStatus' --output text
aws lambda wait function-updated-v2 --function-name "$FUNCTION"
VERSION=$(aws lambda publish-version --function-name "$FUNCTION" --description "$REVISION" \
  --query Version --output text)
# Con SnapStart, la versión no está lista hasta que termina el snapshot (varios minutos).
aws lambda wait published-version-active --function-name "$FUNCTION" --qualifier "$VERSION"
echo "versión $VERSION" >&2
end

log "Probar la versión $VERSION antes de servirla"
healthy "${FUNCTION}:${VERSION}"
end

PREVIOUS=$(aws lambda get-alias --function-name "$FUNCTION" --name "$ALIAS" \
  --query FunctionVersion --output text)

log "Mover $ALIAS: $PREVIOUS -> $VERSION"
aws lambda update-alias --function-name "$FUNCTION" --name "$ALIAS" --function-version "$VERSION" \
  --query FunctionVersion --output text
if ! healthy "${FUNCTION}:${ALIAS}"; then
  if [[ "$PREVIOUS" != "\$LATEST" ]]; then
    echo "Vuelta atrás: $ALIAS -> $PREVIOUS" >&2
    aws lambda update-alias --function-name "$FUNCTION" --name "$ALIAS" \
      --function-version "$PREVIOUS" --query FunctionVersion --output text
  fi
  exit 1
fi
end

if [[ "$KEEP_VERSIONS" -gt 0 ]]; then
log "Conservar las $KEEP_VERSIONS versiones más recientes"
# Nunca la del alias ni $LATEST; las demás antiguas se borran (vuelta atrás = las conservadas).
aws lambda list-versions-by-function --function-name "$FUNCTION" --query 'Versions[].Version' \
  --output text | tr '\t' '\n' | grep -v LATEST | sort -n | head -n "-${KEEP_VERSIONS}" |
  while read -r old; do
    [[ "$old" == "$VERSION" || "$old" == "$PREVIOUS" ]] && continue
    aws lambda delete-function --function-name "$FUNCTION" --qualifier "$old"
    echo "borrada la versión $old" >&2
  done
end
fi

echo "Desplegada la versión $VERSION ($REVISION); vuelta atrás: $PREVIOUS" >&2
{
  echo "### Lambda desplegada"
  echo "- Versión: \`$VERSION\` (commit \`$REVISION\`)"
  echo "- Vuelta atrás: \`aws lambda update-alias --function-name $FUNCTION --name $ALIAS --function-version $PREVIOUS\`"
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
