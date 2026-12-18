# custom/files

System files overlaid onto the image root.

The tree under `custom/files/` mirrors the image filesystem, so
`custom/files/usr/lib/systemd/system/foo.service` lands at
`/usr/lib/systemd/system/foo.service`. Use it for systemd units, presets,
tmpfiles.d and sysusers.d entries, and other system payloads the template ships.

`custom/config/` is the seam for new-user configuration instead. The `customize`
skill decides which seam a given file belongs in.

## Shipped files

- `etc/pki/containers/cosign.pub` — the public key CI signs the image with; the
  `sigstoreSigned` policy scope in `build/25-signing-policy.sh` names it.
- `usr/libexec/pachy-updates-notify` — desktop notifications for automatic
  updates (start and finish), run by the drop-in below.
- `usr/lib/systemd/system/uupd.service.d/50-notify.conf` — drop-in that calls
  the notifier from `ExecStartPre` and `ExecStopPost` of `uupd.service`.
- `usr/share/ublue-os/fastfetch/pachycephalosaurus.ans` — the fastfetch logo
  (truecolour ANSI).
- `etc/xdg/fastfetch/config.jsonc` — fastfetch config naming the logo and the
  modules; the system-wide fallback fastfetch reads on its own.
- `etc/ublue-os/fastfetch.json` — points `ublue-fastfetch` at that config, so
  the `fastfetch`/`neofetch` aliases use it too.

### fastfetch logo

fastfetch is not installed in the image; these files are inert until a user
installs it. When they do, `fastfetch` and `neofetch` (aliased to
`ublue-fastfetch` by the shared layer) show Pachycephalosaurus with the logo.

The config uses `logo.type: "file-raw"` so the ANSI escapes in the `.ans` file
are passed through unmodified — `file` would try to expand `$1`..`$9` colour
placeholders instead. `/etc/xdg/fastfetch/config.jsonc` is fastfetch's own
system fallback (a plain `fastfetch` run picks it up), and
`/etc/ublue-os/fastfetch.json` makes `ublue-fastfetch` pass the same file.

The logo is 40 columns × 20 rows, which leaves room for the modules on the right
of a normal terminal. `tests/template/fastfetch-logo_test.bats` keeps the config
and the shipped logo in agreement.

### Update notifications

`50-notify.conf` wraps every automatic `uupd` run: `pachy-updates-notify start`
sends "Update started" only when an update is actually available (`uupd
update-check`, or pending system Flatpaks), so the four daily timer runs stay
quiet when the system is current, and `finish` reports success — or a critical
"Update failed". Notifications reach the desktop through `machinectl shell
<uid>@ notify-send`, the same path uupd uses, because a root service cannot talk
to a user's session bus. `libnotify` (for `notify-send`) is installed by
`build/20-packages-and-services.sh`.
