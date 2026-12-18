#!/usr/bin/env bats
# Tests for custom/files/usr/libexec/pachy-updates-notify, the helper behind the
# uupd.service drop-in (50-notify.conf) that shows the logged-in user a desktop
# notification when an automatic update starts and when it finishes.
#
# Every external command (loginctl, machinectl, uupd, flatpak) is a PATH stub,
# and the state file lives in a sandbox, so nothing touches the real session,
# the network, or the registry.

SCRIPT="${BATS_TEST_DIRNAME}/../../custom/files/usr/libexec/pachy-updates-notify"

setup() {
	SANDBOX="$(mktemp -d)"
	STUB_BIN="${SANDBOX}/bin"
	mkdir -p "${STUB_BIN}"
	CALL_LOG="${SANDBOX}/calls"
	STATE_FILE="${SANDBOX}/state"
	: >"${CALL_LOG}"

	# loginctl reports a normal user (1000) and root (0); the helper must notify
	# only the former.
	cat >"${STUB_BIN}/loginctl" <<'EOF'
#!/usr/bin/env bash
printf 'UID USER LINGER SESSIONS\n'
printf '1000 alice no 1\n'
printf '0 root no 1\n'
EOF

	# machinectl records the argv it is asked to run in the user's session.
	cat >"${STUB_BIN}/machinectl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${CALL_LOG}"
exit 0
EOF

	# uupd update-check: exit 0 = update available, 77 = current.
	cat >"${STUB_BIN}/uupd" <<'EOF'
#!/usr/bin/env bash
exit "${UUPD_STATUS:-0}"
EOF

	cat >"${STUB_BIN}/flatpak" <<'EOF'
#!/usr/bin/env bash
printf '%s' "${FLATPAK_OUTPUT:-}"
exit 0
EOF

	chmod +x "${STUB_BIN}"/*
	export CALL_LOG STATE_FILE UUPD_STATUS FLATPAK_OUTPUT
	export MACHINECTL="${STUB_BIN}/machinectl"
	export LOGINCTL="${STUB_BIN}/loginctl"
	export NOTIFY_SEND="${STUB_BIN}/notify-send"
	export UUPD="${STUB_BIN}/uupd"
	export FLATPAK="${STUB_BIN}/flatpak"
	export APP_NAME="Test Updates"
}

teardown() {
	rm -rf "${SANDBOX}"
}

run_notify() {
	run bash "${SCRIPT}" "$@"
}

notified() {
	grep -qF -- "$1" "${CALL_LOG}"
}

@test "start: notifies the logged-in user and records the run when an update is available" {
	export UUPD_STATUS=0
	run_notify start
	[ "${status}" -eq 0 ]
	[ -f "${STATE_FILE}" ]
	notified 'shell 1000@'
	notified 'Update started'
	notified 'Downloading updates in the background.'
	notified '--app-name Test Updates'
}

@test "start: never notifies root" {
	export UUPD_STATUS=0
	run_notify start
	[ "${status}" -eq 0 ]
	run grep -F 'shell 0@' "${CALL_LOG}"
	[ "${status}" -ne 0 ]
}

@test "start: stays silent when the image is current and no Flatpaks are pending" {
	export UUPD_STATUS=77 FLATPAK_OUTPUT=""
	run_notify start
	[ "${status}" -eq 0 ]
	[ ! -e "${STATE_FILE}" ]
	[ ! -s "${CALL_LOG}" ]
}

@test "start: notifies when only Flatpaks have updates" {
	export UUPD_STATUS=77 FLATPAK_OUTPUT=$'org.example.App\n'
	run_notify start
	[ "${status}" -eq 0 ]
	[ -f "${STATE_FILE}" ]
	notified 'Update started'
}

@test "finish: reports success and clears the run marker" {
	export SERVICE_RESULT=success
	: >"${STATE_FILE}"
	run_notify finish
	[ "${status}" -eq 0 ]
	[ ! -e "${STATE_FILE}" ]
	notified 'Update finished'
	notified 'Updates were installed.'
	notified '--urgency normal'
}

@test "finish: warns with critical urgency when the run failed" {
	export SERVICE_RESULT=exit-code
	: >"${STATE_FILE}"
	run_notify finish
	[ "${status}" -eq 0 ]
	[ ! -e "${STATE_FILE}" ]
	notified 'Update failed'
	notified '--urgency critical'
	notified 'journalctl -u uupd.service'
}

@test "finish: stays silent when no run was announced" {
	export SERVICE_RESULT=success
	run_notify finish
	[ "${status}" -eq 0 ]
	[ ! -s "${CALL_LOG}" ]
}

@test "an unknown action is rejected without notifying" {
	run_notify bogus
	[ "${status}" -eq 2 ]
	[ ! -s "${CALL_LOG}" ]
}

@test "the helper is valid bash and passes shellcheck" {
	run bash -n "${SCRIPT}"
	[ "${status}" -eq 0 ]
	command -v shellcheck >/dev/null || skip "shellcheck is not installed"
	run shellcheck "${SCRIPT}"
	[ "${status}" -eq 0 ]
}
