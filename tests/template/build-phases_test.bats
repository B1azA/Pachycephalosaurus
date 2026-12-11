#!/usr/bin/env bats
# Contract: every build phase the Containerfile runs directly must be
# executable. The Containerfile invokes `/ctx/build/<phase>.sh` as a program, so
# a script committed without the executable bit fails the image build with exit
# code 126 (permission denied) at that RUN — an error that names neither the
# script nor the cause. This happened with build/25-signing-policy.sh.
#
# Helpers invoked as `bash <path>` (validate-brewfiles.sh, validate-flatpaks.sh,
# copr-helpers.sh via source) are deliberately not covered: they never need the
# bit.

REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"

@test "every Containerfile build phase script is executable" {
	found=0
	while IFS= read -r script; do
		found=1
		# /ctx/build/<name>.sh maps to the repository's build/<name>.sh
		# (the Containerfile does `COPY build /build` and mounts ctx at /).
		path="${REPO_ROOT}/${script#/ctx/}"
		if [[ ! -x "${path}" ]]; then
			echo "${path} is not executable; run 'chmod +x ${script#/ctx/}' — the Containerfile RUN fails with exit 126 without the bit" >&2
			return 1
		fi
	done < <(grep -oE '/ctx/build/[0-9]+-[a-z-]+\.sh' "${REPO_ROOT}/Containerfile" | sort -u)

	# Guard against the regex silently matching nothing.
	[ "${found}" -eq 1 ]
}
