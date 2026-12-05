# Pachycephalosaurus

> ⚠️ **Disclaimer:** This is a personal hobby project built exclusively for my own private use. This image is **not production-ready**.

A custom bootc operating system image based on **Fedora COSMIC Atomic** and built from the [Finpilot](https://github.com/projectbluefin/finpilot) template, assembled from shared OCI layers following the Universal Blue / Bluefin architecture:
- **Base image:** `quay.io/fedora-ostree-desktops/cosmic-atomic`
- **Inherited layers & tooling:** [`projectbluefin/common`](https://github.com/projectbluefin/common) and [`ublue-os/brew`](https://github.com/ublue-os/brew)

---

## Build & Update Workflow (CI/CD)

Unlike the upstream Finpilot template, this repository is simplified to a **single `main` branch** (no separate `stable` branch and no intermediate promotion Pull Requests):

| Branch | Published tag | Behavior |
| :--- | :--- | :--- |
| `main` | `:stable` | Every push or merge to `main` builds the image and publishes it directly as `:stable` to `ghcr.io/b1aza/pachycephalosaurus:stable`. |

### Automated Updates (Renovate)
- **Routine updates & patches (`digest`, `pin`, `patch`, `minor`):** Renovate checks for updates regularly, validates them via the test build (`pr-build.yml`), and automatically merges (`automerge`) them into `main` once checks pass.
- **Major OS releases (`major`, e.g., Fedora 44 → 45):** Renovate opens a Pull Request labeled `needs-owner-merge` and **never automerges it** — it waits for manual review and a human merge click.
- **GitHub Actions runner:** Held at `ubuntu-24.04` to maintain compatibility with `projectbluefin/actions`.

---

## Customizations

- **System packages (`build/20-packages-and-services.sh`):**
  - Removed the default `cosmic-term` and replaced it with native `alacritty`.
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
- **Default user configuration (`/etc/skel/.config`):** `custom/config/` (or `system_files/etc/skel/`)

---

## Usage & Management

### Switch an existing system to this image
```bash
sudo bootc switch --transport registry ghcr.io/b1aza/pachycephalosaurus:stable
sudo systemctl reboot
