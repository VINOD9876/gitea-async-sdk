#!/usr/bin/env bash
# Regenerate gitea-async-sdk from an official Gitea OpenAPI 3 release spec.
# Usage: ./scripts/generate.sh <gitea-version>   (e.g. ./scripts/generate.sh 28.4.0)

set -euo pipefail

VERSION="${1:?Usage: $0 <gitea-version> (e.g. 28.4.0)}"
GENERATOR_IMAGE="${OPENAPI_GENERATOR_IMAGE:-openapitools/openapi-generator-cli:latest}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${REPO_ROOT}"

SPEC_URL="https://raw.githubusercontent.com/go-gitea/gitea/v${VERSION}/templates/swagger/v1-openapi3.generated.json"
SPEC_FILE="gitea-v${VERSION}-openapi3.json"

echo "Downloading Gitea v${VERSION} OpenAPI 3 spec from ${SPEC_URL}..."
curl -fsSL "${SPEC_URL}" -o "${SPEC_FILE}.tmp"

# Substitute Gitea's build-time version and suburl placeholders
python3 - "${SPEC_FILE}.tmp" "${SPEC_FILE}" "${VERSION}" <<'EOF'
import json
import sys

src, dst, version = sys.argv[1], sys.argv[2], sys.argv[3]
with open(src, "r", encoding="utf-8") as f:
    raw = f.read()

raw = raw.replace("0.0.0+GITEA-API-APP-VERSION", version)
raw = raw.replace("/GITEA-API-APP-SUBURL/api/v1", "/api/v1")

# Validate resulting JSON
data = json.loads(raw)
assert data["info"]["version"] == version, f"Unexpected version: {data['info']['version']}"
assert data["servers"][0]["url"] == "/api/v1", f"Unexpected server url: {data['servers']}"

with open(dst, "w", encoding="utf-8") as f:
    f.write(raw)
EOF
rm -f "${SPEC_FILE}.tmp"

# Remove previous generated directories so removed endpoints/models do not linger
rm -rf gitea_async docs test

echo "Running OpenAPI Generator (${GENERATOR_IMAGE})..."
docker run --rm \
  -v "${REPO_ROOT}:/local" \
  "${GENERATOR_IMAGE}" generate \
  -i "/local/${SPEC_FILE}" \
  -g python \
  -c /local/openapitools.config.yaml \
  -o /local

# Remove generator metadata directory if created
rm -rf .openapi-generator

echo "SDK generation complete for Gitea v${VERSION}."
