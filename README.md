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
- **Major OS releases (`major`, e.g., Fedora 44 → 45):** Renovate opens a Pull Request labeled `needs-owner-merge` and **never automerges it** — it waits for manual review and a human merge click.
- **GitHub Actions runner:** Held at `ubuntu-24.04` to maintain compatibility with `projectbluefin/actions`.

---

## Customizations

- **System packages (`build/20-packages-and-services.sh`):**
  - Adds `just`, `gum`, `fzf` and `jq` on top of the base image.
  - Keeps the COSMIC desktop as shipped by the base, including `cosmic-term`.
- **Runtime tooling:**
  - **Homebrew:** Pre-staged at build time and unpacked on first boot (`brew-setup.service`).
  - **Flatpaks:** Declared in `custom/flatpaks/` and installed automatically on first boot (`flatpak-preinstall.service`).
  - **Client updates:** Handled automatically by `uupd` (updates the OS image, Flatpaks, and Brew packages).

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

The image is signed **keyless** in CI, through Cosign's OIDC flow, on the run that
publishes it. There are no keys to generate or store. Verify a published image with:

```bash
cosign verify \
  --certificate-identity-regexp="https://github.com/b1aza/pachycephalosaurus/.github/workflows/" \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  ghcr.io/b1aza/pachycephalosaurus:stable
```

The signature is checked **in CI, on the way to publication, and is not verified on the device.**
The installed system updates over `ostree-unverified-image:docker://…`
(`build/00-image-info.sh`), because the trust policy the image ships has no scope
for this namespace: a signed transport would fall through to
`/etc/containers/policy.json`'s `""` catch-all (`insecureAcceptAnything`) and
report success having checked nothing. Device-side verification is a key-based
signing change first, a policy change second.
