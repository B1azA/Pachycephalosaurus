#!/usr/bin/env bats
# Unit tests for build/25-signing-policy.sh.
#
# The contract under test: the script merges exactly one sigstoreSigned scope
# for the image's namespace into the policy.json Common ships, preserving every
# inherited scope and the default entry, and writes the registries.d
# sigstore-attachments entry for the same namespace. It fails closed when the
# policy or the public key is missing.

SCRIPT="${BATS_TEST_DIRNAME}/../../build/25-signing-policy.sh"

setup() {
	SANDBOX="$(mktemp -d)"
	export IMAGE_NAME="pachy"
	export IMAGE_VENDOR="b1aza"
	export CONTAINERS_DIR="${SANDBOX}/etc/containers"
	export KEY_PATH="${SANDBOX}/etc/pki/containers/cosign.pub"

	mkdir -p "$(dirname "${KEY_PATH}")" "${CONTAINERS_DIR}"
	printf -- '-----BEGIN PUBLIC KEY-----\nkey\n-----END PUBLIC KEY-----\n' >"${KEY_PATH}"

	cat >"${CONTAINERS_DIR}/policy.json" <<'EOF'
{
  "default": [{"type": "insecureAcceptAnything"}],
  "transports": {
    "docker": {
      "ghcr.io/ublue-os": [
        {"type": "sigstoreSigned", "keyPath": "/etc/pki/containers/ublue.pub"}
      ]
    }
  }
}
EOF
}

teardown() {
	rm -rf "${SANDBOX}"
}

@test "25-signing-policy: adds a sigstoreSigned scope for the image namespace" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	run jq -r '.transports.docker["ghcr.io/b1aza/pachy"][0].type' "${CONTAINERS_DIR}/policy.json"
	[ "$output" = "sigstoreSigned" ]
	run jq -r '.transports.docker["ghcr.io/b1aza/pachy"][0].keyPath' "${CONTAINERS_DIR}/policy.json"
	[ "$output" = "${KEY_PATH}" ]
	run jq -r '.transports.docker["ghcr.io/b1aza/pachy"][0].signedIdentity.type' "${CONTAINERS_DIR}/policy.json"
	[ "$output" = "matchRepoDigestOrExact" ]
}

@test "25-signing-policy: preserves inherited scopes and the default entry" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	run jq -r '.default[0].type' "${CONTAINERS_DIR}/policy.json"
	[ "$output" = "insecureAcceptAnything" ]
	run jq -r '.transports.docker["ghcr.io/ublue-os"][0].keyPath' "${CONTAINERS_DIR}/policy.json"
	[ "$output" = "/etc/pki/containers/ublue.pub" ]
}

@test "25-signing-policy: writes the sigstore attachment entry for the namespace" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	[ -f "${CONTAINERS_DIR}/registries.d/pachycephalosaurus.yaml" ]
	grep -qF 'ghcr.io/b1aza/pachy:' "${CONTAINERS_DIR}/registries.d/pachycephalosaurus.yaml"
	grep -qF 'use-sigstore-attachments: true' "${CONTAINERS_DIR}/registries.d/pachycephalosaurus.yaml"
}

@test "25-signing-policy: fails closed when the policy file is missing" {
	rm -f "${CONTAINERS_DIR}/policy.json"
	run bash "${SCRIPT}"
	[ "$status" -ne 0 ]
	[[ "$output" == *"not found"* ]]
}

@test "25-signing-policy: fails closed when the public key is missing" {
	rm -f "${KEY_PATH}"
	run bash "${SCRIPT}"
	[ "$status" -ne 0 ]
	[[ "$output" == *"public key"* ]]
}

@test "25-signing-policy: is idempotent" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	run jq -r '.transports.docker | keys | length' "${CONTAINERS_DIR}/policy.json"
	[ "$output" -eq 2 ]
}
