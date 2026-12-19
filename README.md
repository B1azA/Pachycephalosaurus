# Pachycephalosaurus

> ⚠️ **Disclaimer:** This is a personal hobby project built exclusively for my own private use. This image is **not production-ready**.

A custom bootc operating system image based on **Fedora COSMIC Atomic** and built from the [Finpilot](https://github.com/projectbluefin/finpilot) template, assembled from shared OCI layers following the Universal Blue / Bluefin architecture:

- **Base image:** `quay.io/fedora-ostree-desktops/cosmic-atomic`
- **Inherited layers & tooling:** [`projectbluefin/common`](https://github.com/projectbluefin/common) and [`ublue-os/brew`](https://github.com/ublue-os/brew)

---

## Quick start

The project name is restated in files that cannot read each other, so a rename has
to touch all of them or the image misidentifies itself:

1. `Containerfile` — the `# Name:` comment and `ARG IMAGE_NAME`
2. `Justfile` — the `export IMAGE_NAME` default

`just test-contract` fails when the two disagree. The name actually published is
the repository name: `build-image.yml` derives it from `github.event.repository.name`.

---

## Build & Update Workflow (CI/CD)

Unlike the upstream Finpilot template, this repository is simplified to a **single
`main` branch** (no separate `stable` branch, no candidate channel and no
intermediate promotion Pull Requests):

| Branch | Published tag | Behavior |
| :--- | :--- | :--- |
| `main` | `:stable`, `:latest` | Every push or merge to `main` builds the image and publishes it directly as `:stable` (and `:latest`) to `ghcr.io/b1aza/pachycephalosaurus`. |

### Automated Updates (Renovate)
- **Routine updates & patches (`digest`, `pin`, `patch`, `minor`):** Renovate checks for updates regularly, validates them via the test build (`pr-build.yml`), and automatically merges (`automerge`) them into `main` once checks pass.
- **Major OS releases (`major`, e.g., Fedora 44 → 45):** Renovate lists the new major in the **Dependency Dashboard** issue instead of opening a Pull Request. Tick the box there to let it open a PR (labeled `needs-owner-merge` and assigned to you), then merge it — nothing lands automatically. The base image's namespace also tags unreleased branches, so this keeps a pre-release from showing up as a ready PR.
- **GitHub Actions runner:** Held at `ubuntu-24.04` to maintain compatibility with `projectbluefin/actions`.

---

## Customizations

- **System packages (`build/20-packages-and-services.sh`):**
  - Adds `just`, `gum`, `fzf`, `jq` and `libnotify` on top of the base image.
  - Keeps the COSMIC desktop as shipped by the base, including `cosmic-term`.
- **Runtime tooling:**
  - **Homebrew:** Pre-staged at build time and unpacked on first boot (`brew-setup.service`).
  - **Flatpaks:** Declared in `custom/flatpaks/` and installed automatically on first boot (`flatpak-preinstall.service`).
  - **Client updates:** Handled automatically by `uupd` (updates the OS image, Flatpaks, and Brew packages).
  - **Update notifications:** A `uupd.service` drop-in notifies the logged-in user when an automatic update starts and when it finishes — with a warning if it failed. See `custom/files/README.md`.

---

## Where to Customize

- **Base Fedora version:** `Containerfile` (`FROM quay.io/fedora-ostree-desktops/cosmic-atomic:...`)
- **System RPM packages & services:** `build/20-packages-and-services.sh`
- **CLI tools (Homebrew):** `custom/brew/`
- **GUI applications (Flatpak):** `custom/flatpaks/`
- **Custom `ujust` recipes:** `custom/ujust/`
- **Default user configuration (`/etc/skel/.config`):** `custom/config/`
- **System files overlaid onto `/`:** `custom/files/`

---

## Usage & Management

### Switch an existing system to this image
```bash
sudo bootc switch --transport registry ghcr.io/b1aza/pachycephalosaurus:stable
sudo systemctl reboot
```

### Post-install commands
```bash
ujust install-default-apps    # Install default packages from Brewfile
ujust install-dev-tools       # Install development tools from Brewfile
ujust configure-dev-groups    # Add current user to docker and libvirt groups
ujust install-config          # Re-apply image defaults (backs up existing files)
```

`ujust install-dev-tools` installs these Homebrew formulae from
`custom/brew/development.Brewfile`:

| Formula | What it provides |
| :--- | :--- |
| `git` | Homebrew git, ahead of the system one in `PATH` |
| `gh` | GitHub CLI |
| `lazygit` | Terminal UI for git |
| `neovim` | The `nvim` editor |
| `uv` | Python project and package manager |
| `rustup` | Rust toolchain installer; run `rustup default stable` afterwards |
| `texlive` | TeX distribution, the largest of the set |

Homebrew also pulls each formula's dependencies. `ujust install-default-apps`
reads `custom/brew/default.Brewfile`, which is still an empty template, so it
installs nothing until packages are added there.

### Optional: OpenCode in a sandbox
`ujust setup-opencode-sandbox` writes `~/.local/bin/opencode-server-safe` and a
generated server password in `~/.local/state/opencode-sandbox/server.env`. The
launcher runs `opencode serve` inside bubblewrap, with only `~/AI_Playground`
shared read-write and a throwaway home directory. The same recipe writes and
enables the user service `opencode-sandbox.service`, so the server starts when
you log in.

Prerequisites: `opencode` comes from Homebrew (Control Center's **Agentic
Tools** bundle already includes it, or run `brew install opencode`). `bwrap`
ships with the image because Flatpak depends on bubblewrap.

```bash
ujust setup-opencode-sandbox        # default port 49375
ujust setup-opencode-sandbox 5000   # custom port
systemctl --user status opencode-sandbox.service
systemctl --user restart opencode-sandbox.service
```

The unit is a user service, so it starts with your session. To keep it running
from boot even before you log in:

```bash
sudo loginctl enable-linger "$USER"
```

### Local testing & building
```bash
just build            # Build the container image locally
just build-qcow2      # Build a QCOW2 disk image for a VM
just run-vm-qcow2     # Boot the image in a VM (QEMU or web console)
just build-iso        # Build an installer ISO
just test-unit        # Run the Bats test suite
```

---

## Troubleshooting

| Symptom | Cause | Fix |
| :--- | :--- | :--- |
| No Flatpaks after the first boot | `flatpak-preinstall.service` ran before the network was up, or failed once | `systemctl status flatpak-preinstall.service`; re-run it with `sudo systemctl restart flatpak-preinstall.service` |
| `brew` is not found | Homebrew is unpacked by `brew-setup.service` on first boot | log out and back in; check `systemctl status brew-setup.service` |
| `ujust` shows no custom commands | the merged `/usr/share/ublue-os/just/60-custom.just` was not written | rebuild the image; `build/10-overlay.sh` merges `custom/ujust/*.just` |
| The image does not update | `uupd.timer` only runs on AC power for laptops | `systemctl status uupd.timer`; `sudo systemctl start uupd.service` to update now |

---

## Image signing

The image is signed with a **static key** in CI, with Cosign, on the run that
publishes it. The two repository secrets it needs are `COSIGN_PRIVATE_KEY` (the
cosign private key) and `COSIGN_PASSWORD` (its passphrase). Verify a published
image with:

```bash
cosign verify \
  --key custom/files/etc/pki/containers/cosign.pub \
  ghcr.io/b1aza/pachycephalosaurus:stable
```

The signature is **verified on the device.** Installed systems update over
`ostree-image-signed:docker://…` (`build/00-image-info.sh`), so the client checks
the image against `/etc/containers/policy.json` before deploying it.
`build/25-signing-policy.sh` merges a `sigstoreSigned` scope naming the public
key the image ships at `/etc/pki/containers/cosign.pub`, and writes the
`registries.d` entry that makes containers/image fetch the signature at all. A
machine that cannot verify an image refuses the update.

Key-based signing is what makes device verification possible here: containers/image
matches a cosign signature on the public key in the policy scope, whereas a
keyless (Fulcio) signature names its identity in a URI SAN that the matcher —
which compares `subjectEmail` only — cannot see.
