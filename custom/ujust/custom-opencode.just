# vim: set ft=make :
############################
### custom-opencode.just
############################
## OpenCode as a local server inside a bubblewrap sandbox.
##
## The recipe installs nothing. It writes a launcher, a generated server
## password and a systemd user unit under the user's state/config directories,
## then enables and starts that unit.
##
## `opencode` comes from Homebrew: Control Center's Agentic Tools bundle
## already includes it, or install it with `brew install opencode`.
## `bwrap` ships with the image because Flatpak depends on bubblewrap.

# Create an isolated OpenCode server launcher running in bubblewrap
[group('System')]
setup-opencode-sandbox port="49375":
    #!/usr/bin/env bash
    set -euo pipefail

    PORT="{{ port }}"
    if ! [[ "${PORT}" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
        echo "Invalid port '${PORT}': expected a number between 1 and 65535." >&2
        exit 1
    fi

    for tool in bwrap opencode; do
        if ! command -v "${tool}" >/dev/null 2>&1; then
            case "${tool}" in
                bwrap)
                    echo "Error: bwrap is missing. It ships with the image via bubblewrap." >&2
                    ;;
                opencode)
                    echo "Error: opencode is missing." >&2
                    echo "Install it from Control Center's Agentic Tools bundle or with:" >&2
                    echo "    brew install opencode" >&2
                    ;;
            esac
            exit 1
        fi
    done

    SANDBOX_BASE="${HOME}/AI_Playground"
    SANDBOX_STATE="${XDG_STATE_HOME:-${HOME}/.local/state}/opencode-sandbox"
    FAKE_HOME="${SANDBOX_STATE}/home"
    ENV_FILE="${SANDBOX_STATE}/server.env"
    WRAPPER_BIN="${HOME}/.local/bin/opencode-server-safe"
    BREW_PREFIX="/home/linuxbrew/.linuxbrew"

    install -d -m 700 "${SANDBOX_STATE}" "${FAKE_HOME}"
    install -d "${SANDBOX_BASE}" "$(dirname "${WRAPPER_BIN}")"

    if [[ ! -f "${ENV_FILE}" ]]; then
        if command -v openssl >/dev/null 2>&1; then
            password="$(openssl rand -base64 24)"
        else
            password="$(head -c 32 /dev/urandom | base64 | tr -d '\n')"
        fi
        (
            umask 077
            printf 'OPENCODE_SERVER_PASSWORD=%s\n' "${password}" >"${ENV_FILE}"
        )
        echo "Generated a new server password in ${ENV_FILE}"
    else
        chmod 600 "${ENV_FILE}"
        echo "Keeping the existing ${ENV_FILE}"
    fi

    # The launcher lives in a heredoc indented to the recipe body; just strips
    # that shared indent before the shell sees it.
    cat <<'EOF' >"${WRAPPER_BIN}"
    #!/usr/bin/env bash
    set -euo pipefail

    BASE_DIR="${HOME}/AI_Playground"
    FAKE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}/opencode-sandbox/home"
    ENV_FILE="${XDG_STATE_HOME:-${HOME}/.local/state}/opencode-sandbox/server.env"
    BREW_PREFIX="/home/linuxbrew/.linuxbrew"
    PORT="${1:-{{ port }}}"

    if ! [[ "${PORT}" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
        echo "Invalid port '${PORT}': expected a number between 1 and 65535." >&2
        exit 1
    fi

    OPENCODE_BIN="$(command -v opencode || true)"
    if [ -z "${OPENCODE_BIN}" ]; then
        echo "Error: opencode was not found in PATH." >&2
        echo "Install it from Control Center's Agentic Tools bundle or with:" >&2
        echo "    brew install opencode" >&2
        exit 1
    fi
    if [ ! -f "${ENV_FILE}" ]; then
        echo "Error: ${ENV_FILE} is missing." >&2
        echo "Run: ujust setup-opencode-sandbox" >&2
        exit 1
    fi

    OPENCODE_REAL="$(readlink -f "${OPENCODE_BIN}")"
    BASE_REAL="$(readlink -f "${BASE_DIR}")"

    set -a
    # shellcheck disable=SC1090
    source "${ENV_FILE}"
    set +a

    mkdir -p "${FAKE_HOME}"

    exec bwrap \
        --ro-bind /usr /usr \
        --ro-bind /etc /etc \
        --ro-bind-try /lib /lib \
        --ro-bind-try /lib64 /lib64 \
        --ro-bind-try "${BREW_PREFIX}" "${BREW_PREFIX}" \
        --ro-bind-try /run/systemd/resolve /run/systemd/resolve \
        --symlink usr/bin /bin \
        --symlink usr/sbin /sbin \
        --proc /proc \
        --dev /dev \
        --tmpfs /tmp \
        --tmpfs /var \
        --bind "${FAKE_HOME}" "${HOME}" \
        --bind "${BASE_REAL}" "${BASE_REAL}" \
        --ro-bind-try "${OPENCODE_REAL}" "${OPENCODE_REAL}" \
        --die-with-parent \
        --chdir "${BASE_REAL}" \
        --setenv HOME "${HOME}" \
        --setenv PATH "${BREW_PREFIX}/bin:${BREW_PREFIX}/sbin:/usr/local/bin:/usr/bin:/bin" \
        --setenv OPENCODE_SERVER_PASSWORD "${OPENCODE_SERVER_PASSWORD:-}" \
        "${OPENCODE_REAL}" serve --port "${PORT}" --hostname 127.0.0.1
    EOF
    chmod +x "${WRAPPER_BIN}"

    UNIT_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user"
    UNIT_FILE="${UNIT_DIR}/opencode-sandbox.service"
    install -d "${UNIT_DIR}"

    # Unquoted heredoc: BREW_PREFIX and PORT expand here, while %h stays for
    # systemd to resolve to the user's home directory.
    cat <<EOF >"${UNIT_FILE}"
    [Unit]
    Description=OpenCode Sandbox Server (bwrap)
    After=network-online.target

    [Service]
    Type=simple
    Environment=PATH=${BREW_PREFIX}/bin:${BREW_PREFIX}/sbin:%h/.local/bin:/usr/local/bin:/usr/bin:/bin
    ExecStart=%h/.local/bin/opencode-server-safe ${PORT}
    Restart=on-failure
    RestartSec=3

    [Install]
    WantedBy=default.target
    EOF

    if [[ -n "${XDG_RUNTIME_DIR:-}" ]] && systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user daemon-reload
        systemctl --user enable opencode-sandbox.service
        systemctl --user restart opencode-sandbox.service
        echo "Enabled and started ${UNIT_FILE}"
        echo "For a server that also runs before login: sudo loginctl enable-linger $(id -un)"
    else
        echo "systemd user manager is not reachable; ${UNIT_FILE} was written but not enabled." >&2
    fi

    echo "Done: ${WRAPPER_BIN}"
    echo "Start the sandboxed server with: opencode-server-safe [port]"
    echo "It listens on http://127.0.0.1:${PORT}"
