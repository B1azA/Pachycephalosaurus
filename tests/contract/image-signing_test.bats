#!/usr/bin/env bats
# Contract: the update transport in image-info.json and the trust policy the
# image actually ships must agree. They are written in different files that
# cannot read each other, and getting them out of step is silent in both
# directions:
#
#   signed transport, no matching policy scope -> verification "succeeds"
#       against Common's `""` catch-all (insecureAcceptAnything) and checks
#       nothing, while image-info.json and the README claim it does.
#   policy scope, unverified transport -> the scope is never consulted, so a
#       signature the operator believes is enforced is not.
#
# The image is signed with a static key in CI and verified on the device: the
# transport is `ostree-image-signed:`, build/25-signing-policy.sh merges a
# sigstoreSigned scope naming the public key the image ships, and the README
# says so. A change to any one of those without the others fails here, which is
# the point: this is a deliberate posture that has to move as a unit.

REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
IMAGE_INFO_SRC="${REPO_ROOT}/build/00-image-info.sh"
PUBKEY="${REPO_ROOT}/custom/files/etc/pki/containers/cosign.pub"

# Comments in the build scripts discuss the policy at length; only executable
# lines can change what the image ships.
grep_code() {
	grep -nE "$1" "${REPO_ROOT}"/build/*.sh "${REPO_ROOT}"/build/*.sh.example |
		grep -vE ':[0-9]+:[[:space:]]*#'
}

@test "image-signing: the update ref uses a signed transport" {
	run grep -cE '^IMAGE_REF="ostree-image-signed:docker://' "${IMAGE_INFO_SRC}"
	[ "$status" -eq 0 ]
	[ "$output" -eq 1 ]
}

@test "image-signing: no build phase claims an unverified transport" {
	run grep_code 'ostree-unverified-image:'
	[ "$status" -ne 0 ]
}

@test "image-signing: the update ref keeps the docker:// spelling" {
	# `just build-iso` recovers the published reference from image-info.json
	# with `sed 's|.*docker://||'`. A registry-shorthand transport such as
	# ostree-image-signed: with no docker:// would not be stripped, and the ISO
	# would be built against a reference still carrying the transport prefix.
	run grep -F "sed 's|.*docker://||'" "${REPO_ROOT}/Justfile"
	[ "$status" -eq 0 ]
}

@test "image-signing: the image ships the signing public key" {
	[ -f "${PUBKEY}" ]
	run grep -qF 'BEGIN PUBLIC KEY' "${PUBKEY}"
	[ "$status" -eq 0 ]
}

@test "image-signing: a build phase merges a sigstoreSigned policy scope" {
	run grep_code 'sigstoreSigned'
	[ "$status" -eq 0 ]
	run grep_code 'keyPath'
	[ "$status" -eq 0 ]
}

@test "image-signing: a build phase enables sigstore attachments" {
	# Without use-sigstore-attachments for this namespace the client does not
	# even fetch the signature, so the scope above would never be consulted.
	run grep_code 'use-sigstore-attachments: true'
	[ "$status" -eq 0 ]
}

@test "image-signing: policy.json is merged, never replaced wholesale" {
	# /etc/containers/policy.json is a single file with no drop-in directory, so
	# shipping one through custom/files would replace Common's and freeze every
	# inherited scope.
	[ ! -e "${REPO_ROOT}/custom/files/etc/containers/policy.json" ]
}

@test "image-signing: the README says where the signature is checked" {
	run grep -F 'verified on the device' "${REPO_ROOT}/README.md"
	[ "$status" -eq 0 ]
}
