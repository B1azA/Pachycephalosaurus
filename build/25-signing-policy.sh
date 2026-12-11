#!/usr/bin/env bash

set -euo pipefail

###############################################################################
# Signing trust policy
###############################################################################
# The image updates over `ostree-image-signed:`, so the client consults
# /etc/containers/policy.json before it deploys anything. That file arrives from
# Common's shared overlay (10-overlay.sh) already carrying scopes for other
# namespaces; this phase adds exactly one scope for this image and never
# rewrites the file wholesale, so every inherited scope survives.
#
# It also writes the registries.d entry that tells containers/image to fetch the
# cosign signature for this namespace. Without it the client does not even look
# for a signature, so the policy entry above would never be consulted.
#
# This runs after the package phase, so jq is present.
###############################################################################

: "${IMAGE_NAME:?IMAGE_NAME must be set}"
: "${IMAGE_VENDOR:?IMAGE_VENDOR must be set}"

# Test seams: the Containerfile build leaves these at the real image paths.
CONTAINERS_DIR="${CONTAINERS_DIR:-/etc/containers}"
POLICY="${CONTAINERS_DIR}/policy.json"
REGISTRIES_DIR="${CONTAINERS_DIR}/registries.d"
KEY_PATH="${KEY_PATH:-/etc/pki/containers/cosign.pub}"

SCOPE="ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}"

if [[ ! -f "${POLICY}" ]]; then
	echo "ERROR: ${POLICY} not found; Common's shared layer should have provided it" >&2
	exit 1
fi

if [[ ! -f "${KEY_PATH}" ]]; then
	echo "ERROR: ${KEY_PATH} not found; the image must ship its signing public key" >&2
	exit 1
fi

# Merge, do not replace: add this namespace's scope alongside whatever Common
# shipped, using jq so the inherited scopes stay byte-for-byte intact.
tmp="$(mktemp)"
jq --arg scope "${SCOPE}" --arg key "${KEY_PATH}" '
	.transports //= {} |
	.transports.docker //= {} |
	.transports.docker[$scope] = [
		{
			"type": "sigstoreSigned",
			"keyPath": $key,
			"signedIdentity": {"type": "matchRepoDigestOrExact"}
		}
	]
' "${POLICY}" >"${tmp}"
mv "${tmp}" "${POLICY}"

install -d -m0755 "${REGISTRIES_DIR}"
cat >"${REGISTRIES_DIR}/pachycephalosaurus.yaml" <<EOF
docker:
  ${SCOPE}:
    use-sigstore-attachments: true
EOF

echo "Trust policy: ${SCOPE} verified with ${KEY_PATH}"
