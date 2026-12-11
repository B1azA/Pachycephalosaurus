---
name: ci
description: >-
  GitHub Actions, Renovate, the single-branch release model, and signing.
  Use when changing workflows, dependency policy, or releasing.
---

# CI

## Workflows

| Workflow | Trigger | Does |
|---|---|---|
| `build-image.yml` | push to `main`, dispatch | Builds, signs, and pushes the image as `:stable` and `:latest`. |
| `pr-validation.yml` | pull request, merge queue | The `validate` check: shellcheck and hadolint. |
| `pr-build.yml` | pull request, merge queue | The `PR image build` check: builds the image (no push, no signing) and runs the same package scan as main, failing on a broken scan, when the Containerfile, Justfile, `.dockerignore`, `build/`, `custom/`, `build-image.yml` or the workflow itself changes; passes in seconds otherwise. |
| `validate-brewfiles.yml` | pull request, merge queue | The `Validate Brewfiles` check: Brewfiles, without evaluating them. |
| `validate-flatpaks.yml` | pull request, merge queue | The `Validate Flatpaks` check: Flatpak preinstall files against Flathub. |
| `validate-justfiles.yml` | pull request, merge queue | The `Validate Justfiles` check: `just check`. |
| `validate-renovate.yml` | pull request, merge queue, push | The `Validate Renovate config / Validate Renovate config` check: Renovate config. This is a reusable-workflow caller, so GitHub reports the check context as the caller job name plus the reusable job name; use this full two-part name when setting the required check. |
| `unit-tests.yml` | push, pull request, merge queue | The `BATS unit tests` check. |
| `ci-alert.yml` | completed `build-image.yml` run on `main` | Opens/reopens or closes the `[CI] Build and Push Image failed on main` issue. |
| `renovate.yml` | schedule, config change | Runs Renovate. |
| `clean.yml` | schedule | Deletes images older than 90 days. |

Most are thin callers of reusable workflows in `projectbluefin/actions`.

## The release model

This is a **single-branch** fork of the template. `main` is the only branch and
the production branch: every push or merge to `main` builds the image and
publishes it directly as `:stable` and `:latest`. There is no separate `stable`
branch, no candidate `:stable-testing` channel and no promotion step — the old
two-branch model (`main` → promotion PR → `stable`) was removed. The README owns
the release table.

The SBOM is generated at build time, not scanned on the release run.
`build-image.yml` installs Syft and scans the already-built local image with the
Justfile's `sbom` recipe (`SYFT=<syft> sudo -E just sbom <image> <tag>
sbom-current`). Syft's `podman:` source talks to the Podman API socket, which
this rootful build has no rootful instance of (#683), so the recipe mounts the
image with `podman image mount`, scans it as a directory (`dir:`), and unmounts
it even when the scan fails. That reads the layers from the btrfs podman storage
this build already used, with no daemon and no second copy of the ~3 GB image,
and the SBOM still describes the exact digest that is pushed. It catalogs with
`rpm-db-cataloger`, `--parallelism 1`, and the workflow uploads it as the
`sbom-<image-name>` artifact. Keep the Syft command in the recipe only:
`tests/template/justfile-sbom_test.bats` fails if a workflow calls Syft directly.

The `PR image build` check (`pr-build.yml`) runs the same recipe on the image it
just built, and there a failed scan, or one that lists fewer than 500 packages,
fails the check (#686). On main the scan stays non-blocking, so without the PR
check a broken scan only shows up in main's build log. `build-image.yml` is a PR
build input for this reason, so a change to main's scan alone still builds and
scans.

The SBOM steps on main are `continue-on-error` and each runs only after the
previous one succeeded, so a failed main scan still permits the image to be
pushed and signed and no partial artifact is uploaded, but the build fails at its
final step when no digest was recorded. Syft installation gets two retries. The
artifact is kept for 90 days.

## Signing

Static-key signing via Cosign, on the run that publishes the image. The private
key and its passphrase live in the `COSIGN_PRIVATE_KEY` and `COSIGN_PASSWORD`
repository secrets; the public key is committed at
`custom/files/etc/pki/containers/cosign.pub` and ships in the image at
`/etc/pki/containers/cosign.pub`. `build-image.yml` signs with
`signing-mode: key`, verifies against the shipped public key, and fails the build
when the signature is missing — an unsigned push would be rejected by every
installed machine.

Installed systems update over `ostree-image-signed:docker://…`, so the client
verifies the image against `/etc/containers/policy.json` before deploying it.
`build/25-signing-policy.sh` merges one `sigstoreSigned` scope naming the public
key into the policy Common ships (via jq — never replacing the file, which would
freeze the inherited scopes) and writes the `registries.d`
`use-sigstore-attachments` entry the client needs to fetch the signature at all.
`tests/contract/image-signing_test.bats` fails if the transport, the shipped key,
the policy scope, the registries.d entry or the README claim move apart.

Key-based, not keyless, is what makes this work: containers/image matches a
cosign signature on the public key in the policy scope, while a keyless Fulcio
certificate names its identity in a URI SAN and containers/image compares on
`subjectEmail` alone (a standing FIXME in `signature/fulcio_cert.go`). A GitHub
Actions certificate carries no email SAN, so no keyless policy entry can match.
New bundle format must stay off (`new-bundle-format: false`): containers/image
discovers signatures only through the legacy `.sig` tag.

`build-image.yml`'s own `cosign verify` step must pass `--new-bundle-format=false`
too. cosign v3 flipped that flag's default to `true`, which makes `verify` check
the new OCI-bundle (attestation) format; the image's only new-format artifact is
the keyless SLSA provenance attestation, so the default fails with "no matching
attestations: expected key signature, not certificate" even though the legacy
`.sig` signature is valid. The flag is deprecated and will eventually be removed,
at which point `cosign verify` cannot check a legacy-signed image at all — the
reusable's `.sig` assertion and the "Fail if the image was not signed" gate are
the durable checks, and device verification is the real one.

Rotating the key is a deliberate act: generate a new pair, replace both secrets,
commit the new `cosign.pub`, and rebuild — machines then trust the new key on the
next update.

## Renovate

Self-hosted through `projectbluefin/actions`. It pins GitHub Actions to SHAs and
updates image digests. The policy lives in `.github/renovate.json`: updates below
a major automerge once checks pass; a major waits for a pull request. A Fedora
base-image major (`quay.io/fedora-ostree-desktops/*`) is gated one step earlier:
`dependencyDashboardApproval: true` lists it in the Dependency Dashboard instead
of opening a PR, and the owner ticks the checkbox to let Renovate open it. The
namespace also tags unreleased branches, so this keeps a pre-release from showing
up as a ready PR. The PR that then opens carries the `needs-owner-merge` label and
is assigned to the owner. `automerge: false` only stops Renovate; a merge bot can
still merge the pull request once checks pass. projectbluefin's hive honours that
label and leaves the merge to the owner. `build-image.yml` is kept on its own
`release-workflows-` branch and always uses `automerge: false`; the hive handles
its updates as a human-merge path, with one exception: it merges a pin-only update
(a SHA or digest pin bump) once checks pass. Anything else, a major included,
waits for a person. The same pin-only exception applies to hive updates, even
when they are not Renovate pull requests.

Renovate needs the `RENOVATE_TOKEN` secret and auto-merge enabled. Both are
onboarding steps. The secret is optional: with it unset the workflow logs a skip
and the run stays green, which is how upstream runs, where an org-wide app does
the work instead. The check sits in its own `token` job because a job that calls
a reusable workflow cannot hold steps, and `jobs.<job_id>.if` cannot read the
secrets context — `secrets` in a job-level `if` is a parse error, not a skip.

Automerge deliberately covers GitHub Actions SHA bumps, which reverses a guard
upstream kept. Those SHAs run in jobs holding `packages: write`,
`id-token: write`, and `secrets: inherit`, and the PR image build runs only when
the image's inputs change, which an action bump does not (except one in
`build-image.yml`, a build input since #686), so a bump merges with only
shellcheck, hadolint, and the test suite having run. Putting the guard back is one
rule — `matchManagers: ["github-actions"]` with `automerge: false`.

## Making a change

1. Open a pull request against `main`.
2. Wait for `validate` and the image build.
3. Merge. `main` publishes `:stable` and `:latest` directly.

## Apt mirror resilience

The `unit-tests.yml` `Install bats` step runs `apt-get` against the runner
image's stock Ubuntu mirrors. A slow mirror can leave apt waiting past the
10-minute job timeout, cancelling a run whose diff cannot have caused the
stall (issue #497, observed on PR #492 head 5769c24, job 112944421448). The
step fronts both `apt-get update` and `apt-get install` with `timeout 180`,
passes `-o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 -o
Acquire::Retries=2` to each so a stalled socket fails fast from either
half, and `--no-install-recommends` to skip the `bats-doc` package the
workflow never reads. The wall-clock cap is what catches a slow-but-alive
mirror; the per-call timeouts only fire on inactivity.

## Skipped cases pass the job

bats reports a skipped case as `ok … # skip`, so `unit-tests.yml` stays green
when a whole file skips. Ubuntu's AppArmor restriction blocks unprivileged
user namespaces by default. `unit-tests.yml` lifts that restriction on its
ephemeral runner before the suite and checks that `unshare -rm` can mount a
tmpfs; failure stops the job rather than silently skipping VM launch coverage.
The `run-vm` cases need that isolation for tmpfs mounts over firmware paths and
`/dev/kvm`. Check the test log for `# skip unprivileged user namespaces are
unavailable` after changing the runner or namespace setup; none should appear.

Prefer stubbing privileged commands on PATH when absolute paths do not require
mount isolation: `sudoif` resolves `sudo` with `command -v` and the recipes call
it by name, so one recording stub catches both, and setting `SUDO_USER`
short-circuits `_rootful_load_image`. The installer-build file was
namespace-gated and skipped all 24 cases until issue #660.

## Assertions that cannot fail

bash exempts a `!`-negated command from `set -e`, so a bare `! grep …` that is
not the last command of a bats case never fails it. Write `run grep …` then
`[ "$status" -eq 1 ]` instead: `run` records the exit code in `$status` without
failing, so the following `[ "$status" -eq 1 ]` is what fails the case.

A stub has to honour the argument it models. A stub that returns every result
whatever its `--limit` says cannot catch a workflow narrowed to the newest run,
so the behavioural case passes on the same mutant the textual one guards. Parse
the flag in the stub and vary the output.
