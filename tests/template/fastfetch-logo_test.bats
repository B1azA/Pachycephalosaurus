#!/usr/bin/env bats
# Contract for the fastfetch logo this image ships.
#
# fastfetch is NOT installed in the image. These files are inert until a user
# installs fastfetch themselves, at which point `fastfetch` and `neofetch`
# (aliased to ublue-fastfetch by the shared layer) must show Pachycephalosaurus
# with the logo below.

REPO_ROOT="$(cd "${BATS_TEST_DIRNAME}/../.." && pwd)"
FILES="${REPO_ROOT}/custom/files"
LOGO="${FILES}/usr/share/ublue-os/fastfetch/pachycephalosaurus.ans"
CONFIG="${FILES}/etc/xdg/fastfetch/config.jsonc"
WRAPPER="${FILES}/etc/ublue-os/fastfetch.json"

json() {
	python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))'"$1"')' "$2"
}

@test "fastfetch: the logo is shipped and carries truecolour escapes" {
	[ -f "${LOGO}" ]
	[ -s "${LOGO}" ]
	run grep -qF $'\033[38;2;' "${LOGO}"
	[ "${status}" -eq 0 ]
}

@test "fastfetch: the config is valid JSON with a file-raw logo" {
	[ -f "${CONFIG}" ]
	run json '["logo"]["type"]' "${CONFIG}"
	[ "${status}" -eq 0 ]
	[ "${output}" = "file-raw" ]
}

@test "fastfetch: the config points the logo at the shipped file" {
	want="/usr/share/ublue-os/fastfetch/pachycephalosaurus.ans"
	run json '["logo"]["source"]' "${CONFIG}"
	[ "${status}" -eq 0 ]
	[ "${output}" = "${want}" ]
	# That absolute path must map to a file we actually ship under custom/files.
	[ -f "${FILES}${want}" ]
}

@test "fastfetch: ublue-fastfetch is pointed at our config" {
	[ -f "${WRAPPER}" ]
	run json '["fastfetch-config"]' "${WRAPPER}"
	[ "${status}" -eq 0 ]
	[ "${output}" = "/etc/xdg/fastfetch/config.jsonc" ]
	[ -f "${FILES}${output}" ]
}
