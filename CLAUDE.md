# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Key commands

```bash
# Apply home-manager config (most common)
home-manager switch --flake .#lenny --refresh

# Apply NixOS system config
sudo nixos-rebuild switch --flake .#laptop
# NB: the flake attr is `laptop` but networking.hostName is still `lenny-laptop`,
# so the attr must always be given explicitly — bare `--flake .` will not resolve.

# Format nix files
nix fmt

# After home-manager switch, reload sway config
swaymsg reload

# Restart a systemd user service manually
systemctl --user restart <service>
```

## Architecture

This is a Nix flake managing both NixOS system configs (`nixosConfigurations`) and home-manager configs (`homeConfigurations`) for a single user (lenny) on a laptop.

- `flake.nix` — entry point, wires inputs (nixpkgs unstable + stable, home-manager, sops-nix, lanzaboote, ovm) and outputs
  and defines `username` / `stateVersion` once, passed to both `hosts/` and `homes/`
- `hosts/` — NixOS system configurations (hardware, kernel, system packages); `hosts/common/configuration.nix` is the base shared by every host (nix settings, caches, core packages), `hosts/laptop/` the machine itself
- `homes/` — home-manager configurations per user/machine
  - `homes/common/` — shared modules: apps, windowManagers, widgets, scripts. Only some are imported by the profile; the rest (alacritty, ghostty, hyprland, i3, polybar, waybar, rofi, dunst, mako, …) are kept deliberately so the setup can be switched — they are not dead code. Same for unimported host modules (`hosts/common/system/grub`) and opt-in modules (`natHotspot`, `misc.git`).
  - `homes/lenny/` — the user profile, imports from common; `homes/lenny/displays.nix` holds the machine-specific bits (display ports, scale, wallpaper, lockscreen, Fn keys) via the `windowManager` option
- `modules/` — custom NixOS and home-manager modules (option declarations)
- `pkgs/` — custom packages
- `overlays/` — nixpkgs overlays

## Disk encryption

Root is LUKS2 (`cryptroot` on `nvme0n1p2`, `aes-xts-plain64`, 512-bit key) holding a btrfs
volume with subvolumes; configured in `hosts/laptop/hardware.nix`. The passphrase is asked
in the initrd by systemd-cryptsetup.

**The ~1.5s pause after typing the passphrase is normal** — it's the deliberate argon2id
key derivation (LUKS2 tunes it to ~1–2s at format time), not a problem. Measured on
2026-10-25: prompt at 3.8s, passphrase done 8.5s, unlocked 10.0s. `systemd-analyze`'s
`initrd` figure (~8s) mostly counts typing time. Runtime I/O cost is negligible (the
Ryzen 7 8845HS has AES-NI). The biggest boot cost is firmware (~8s), unrelated to LUKS.

Check it again with:

```bash
journalctl -b -o short-monotonic | grep -iE 'password query|cryptroot'
```

**Secure Boot + TPM unlock** (`hosts/laptop/bootloader.nix`): lanzaboote signs the UKIs with
sbctl keys in `/var/lib/sbctl` (enrolled with `--microsoft`, needed for Windows and the
NVIDIA option ROM). `measuredBoot` rebuilds a systemd-pcrlock policy (PCRs 0/4/7) at each
switch, and cryptroot unlocks from the TPM with **no PIN** (deliberate choice); the
passphrase stays as fallback. The policy lives in a TPM NV index that can only be rewritten
while the *old* policy still matches (its auto recovery PIN is sealed the same way), so
after a firmware update or any Secure Boot key change a switch fails with
"Failed to submit AuthorizeNV policy". Fix: `systemd-pcrlock remove-policy`
(`/run/current-system/systemd/lib/systemd/`), `nixos-rebuild boot`, then
`systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrlock=/var/lib/systemd/pcrlock.json`
on the LUKS device. Windows has its own disk and ESP; lanzaboote ignores
`systemd-boot.windows` (its EFI shell is unsigned, Secure Boot refuses it with "shell.efi not
permitted"). Instead the `windowsBootEntry` activation script copies `EFI/Microsoft` from the
Windows ESP (by UUID `C2EB-CEE0`) onto `/boot` at each switch, so systemd-boot auto-detects it as
`auto-windows`: `systemctl reboot --boot-loader-entry=auto-windows` boots it once. Never
use `/dev/nvme0n1`/`nvme1n1` in config — the two disks swap names between boots.

## Networking / Tailscale

Configured in `hosts/laptop/networking.nix`.

- **Wi-Fi: NetworkManager on wpa_supplicant (default backend), power save off.** On IONIS
  (campus 802.1X, PEAP/MSCHAPv2) roams stalled at "EAP authentication started" with power
  save on. iwd was tried and failed PEAP on IONIS after roams, so it's not used. Manage
  Wi-Fi with `nmcli`/`nmtui` only — `iwctl` can't log into 802.1X networks.

- **Tailscale is enabled** with `extraSetFlags = ["--operator=lenny"]`, so `tailscale up` /
  `tailscale down` (and the first login) work **without sudo**. `down` only disconnects;
  `tailscaled` keeps running. Operator also allows `serve`/`funnel` and exit-node changes —
  keep Funnel disabled in the tailnet policy unless needed.
- **DNS goes through systemd-resolved** (NetworkManager uses it automatically). Without it,
  tailscaled rewrote `/etc/resolv.conf` via openresolv to `100.100.100.100` and lookups
  timed out after network changes. Now Tailscale only claims `ts.abe.lc` (split DNS);
  check with `resolvectl status`.
- **`openFirewall = false` on purpose** (written out explicitly). NAT traversal works through
  the stateful firewall without opening UDP 41641, and on a laptop the upstream NAT matters
  more. Flip it to `true` only if `tailscale status` shows peers stuck on `relay "..."`.
- **openssh is disabled for now** (`services.openssh.enable = false`). With Tailscale on, an
  open port 22 would be reachable from every tailnet device. Before re-enabling, check
  `PasswordAuthentication` is off and/or restrict SSH with tailnet ACLs.

## Quickshell bar

The bar is managed by `homes/common/widgets/quickshell/`. Config lives in `./config/` (QML files), deployed via `xdg.configFile."quickshell".source = ./config`. Quickshell runs as a systemd user service that carries `X-Restart-Triggers` on the config path (must be a string: `"${...}"`). As with Emacs, that doesn't reliably restart user units, so run `systemctl --user restart quickshell` after a switch.

- `bar/Bar.qml` — root panel window, layout only (left/center/right)
- `bar/Theme.qml` — `pragma Singleton` palette chosen by `look`: `"catppuccin"` (Macchiato), `"spooky"` (chill pixel-art Halloween — DepartureMono Nerd Font, a few spooky widget glyphs; pairs with `assets/Wallpapers/spooky-pixel.png`, set separately in `homes/lenny/displays.nix`) or `"paper"` (current: neo-brutalist cream cards, ink outline + hard shadow, DepartureMono, matching the lockscreen). Also font and pill metrics. Quickshell picks the singleton up without a `qmldir`. Never hardcode hex colours in widgets.
- `bar/Card.qml` — base surface of every pill and popup: ink border + hard offset shadow when `Theme.border`/`Theme.shadow` are non-zero (paper only), a plain rounded rect otherwise.
- `bar/BarPill.qml` — base for every pill (`text`, `tooltip`, `clicked`/`rightClicked`/`wheel(delta)`)
- `bar/Tooltip.qml` — `PopupWindow` anchored below its target. Tooltips must be popups: anything drawn above y=0 inside the bar is clipped.
- `bar/SystemRings.qml` — CPU/RAM/GPU rings polled via `Process`. The dGPU uses RTD3 (`finegrained`), and `nvidia-smi` wakes it, so the GPU ring only runs it when a process other than sway (which always holds the card for the HDMI port) has `/dev/nvidiaN` open: it shows `off` when the GPU is powered down, `0%` when it's awake but unused, and `--` when `nvidia-smi` fails, typically "Driver/library version mismatch" after a rebuild bumps the NVIDIA driver without a reboot.
- `bar/RingWidget.qml` — single ring: arc canvas + icon + percentage inline at center
- `bar/Notifications.qml` — swaync state via `swaync-client --subscribe-waybar`. Left click toggles DND, right click opens the panel.
- Workspaces/window title use `Quickshell.I3` / `ToplevelManager`, and audio uses `Quickshell.Services.Pipewire`. No polling for these (Fn volume keys need no refresh hook). Brightness, battery, network and CPU/RAM still poll.
- All `sh -c` commands in QML need `PATH` set — handled in the systemd service `Environment`
- Test the working tree without switching: `quickshell -p homes/common/widgets/quickshell/config` (runs a second bar; Ctrl-C to stop)
- `lock/shell.qml` — the lockscreen, a separate Quickshell instance started by sway's `Mod+x` (`quickshell -p ~/.config/quickshell/lock`, wallpaper via `LOCK_WALLPAPER`). Session-lock protocol + the `swaylock` PAM service; its palette is local to the file (same paper look). The password field fills while PAM checks and unlocks only once the fill finishes; a wrong password smashes it into falling shards. The lock surface exists once per screen, so its animations are driven by `root.accepted`/`root.rejected` and `pam.active`, never by ids from outside the surface. Locking is manual only — no swayidle, on purpose. Running it locks for real; if it breaks, sway stays locked: Ctrl+Alt+F2, then `WAYLAND_DISPLAY=wayland-1 swaylock`.

## Sway

Config in `homes/common/windowManagers/sway/default.nix`. The `windowManager` option (defined in `modules/home-manager`) lets each machine profile set display ports, scale, wallpaper, lockscreen. Gaps: `inner=0, outer=0` (Alt+Shift+x/z adjust inner gaps live; Alt+Shift+r resets to `inner=5, outer=0`).

## Emacs

Config in `homes/common/apps/emacs/`:

- `default.nix` — installs **`pkgs.emacs-pgtk`** (native Wayland), Emacs packages via `extraPackages`, and runs Emacs as a systemd **daemon** (`services.emacs`). Also puts LSP server binaries in `home.packages`, plus an `emacs-gui` wrapper (`emacsclient -c -a emacs`) so bemenu can launch a GUI frame.
- Per-topic modules — there is **no `init.el`** (it was removed in `b320ed7`). Each module contributes its own `extraPackages` + `extraConfig`, which home-manager merges and concatenates (ordered via `lib.mkOrder`) into one generated `default.el`: `ui.nix` (core UI, font, transparency, temp-file settings — order 200), `theme.nix` (theme, modeline, icons, which-key — 300), then at order 500 `completion.nix`, `editing.nix`, `vcs.nix`, `ai.nix` (Copilot), `lsp.nix`, `mail.nix`.

**Editor split (important):** GUI Emacs is the primary editor for real work; **vim (nvim) is the TTY editor**. The TTY Emacs renderer could never guarantee zero ghost lines on async LSP updates, so terminal editing was abandoned. Wiring: `EDITOR=nvim` in bash (the login shell; the zsh module sets it too but is off — `apps.zsh.enable` is unset), `core.editor=nvim` in git, `services.emacs.defaultEditor = false`. Launch GUI Emacs via `emacs-gui` (search it in bemenu) or the `ec` alias. The `e` alias (`emacsclient -t`) still exists but is not the default.

Key facts (gotchas that cost real debugging):

- **Must be `pkgs.emacs-pgtk`, not `pkgs.emacs`.** GUI transparency (`alpha-background`) only composites on native Wayland; the standard build runs via XWayland where sway won't composite it. `ui.nix` sets `alpha-background 85` on `default-frame-alist` + the current frame + `after-make-frame-functions` (the daemon serves frames created after startup).
- **LSP servers must be in `home.packages`**, not just an interactive shell — the daemon's PATH is what eglot sees. Servers: ocaml-lsp, nixd, clang-tools (clangd), yaml-language-server, tinymist (typst), pyright. coq-lsp (Rocq) comes from `homes/common/apps/rocq/`.
- **`nix develop` never reaches the daemon.** `ec`, `e` and `emacs-gui` only ask the daemon for a frame, and it keeps the environment it started with. Dev shell tools reach Emacs through `envrc.nix` instead: the project needs a `.envrc` with `use flake`, allowed once with `direnv allow`, and envrc then applies it per buffer (`C-c e` for its commands).
- **eglot inlay hints are disabled** (`:inlayHintProvider`) — they cluttered code with `nmemb:` / `size:` style labels.
- **nerd-icons need the dedicated symbol font.** Install `nerd-fonts.symbols-only` (SYSTEM font, `hosts/laptop/default.nix` → needs `nixos-rebuild`) AND set `nerd-icons-font-family "Symbols Nerd Font Mono"` in `theme.nix`. IosevkaTerm's Nerd patch is incomplete and renders some icons (e.g. the `.nix` filetype icon) as tofu. IosevkaTerm Nerd Font remains the *default text* face.
- **No color emoji in GUI — do not add `emojify`.** This pgtk build renders color-emoji fonts (Noto CBDT, Twitter SBIX) as tofu. `emojify` renders emoji as images but does network I/O + a stdin y/n prompt at startup, which crash-loops then freezes the headless daemon. One dashboard-footer emoji shows as a box; that's accepted.
- **Copilot chat — install exactly one implementation.** copilot.el (0.9.0+) bundles a full first-party `copilot-chat.el`, so the standalone `copilot-chat` package is deliberately **not** installed and `ai.nix` has no `load-path` hack. Both files `(provide 'copilot-chat)`, so adding the separate package back makes load order decide which wins. Also do **not** set `copilot-server-executable`: nixpkgs already patches it to copilot-language-server's absolute store path, and overriding it with a bare name downgrades that to a `$PATH` lookup. Completion keys (TAB, C-<tab>, M-n/M-p) are bound upstream in `copilot-completion-map` — re-binding them via `:bind` forces an eager load at daemon startup.
- **No temp files:** backups, autosaves, and lockfiles are all disabled in `ui.nix`.
- **Theme:** `catppuccin-theme` with a custom `paper` flavor (the bar/rio palette, defined with `define-catppuccin-flavor-from` so every Catppuccin face is covered). The startup flavor is the `flavor` binding at the top of `theme.nix` (`"paper"` or any stock flavor); `C-c t` (`my/theme-toggle`) switches paper ↔ macchiato at runtime.

### AI in Emacs — current state and options

**Copilot chat is pinned to `copilot-chat-model = "auto"` because the GitHub Copilot
Student plan allows nothing else.** As of GitHub's 2026-03-12 change, free student accounts
cannot self-select premium models (Claude Opus/Sonnet, GPT-5.4); the model picker is
reduced to `auto`, which routes to those models server-side without naming one. This is an
account entitlement, not a config bug — restarting the daemon or the language server will
not add models. Verified on this account: the server returns exactly `("auto")`.

Check what the account actually offers (authoritative — beats guessing a slug, since
`copilot-chat-model` is sent verbatim and an id you lack fails every turn with
"No model configuration found for id ..."):

```elisp
M-: (mapcar (lambda (m) (plist-get m :id)) (copilot-chat--chat-models))
```

If that errors with "Not authenticated ... 401", the token is stale: `M-x copilot-logout`,
`M-x copilot-login`, then restart the daemon (copilot.el caches a failed model lookup for
the whole session, so chat keeps failing until that cache clears).

Unlocking manual model selection requires Copilot Pro/Pro+/Enterprise. Inline completion
and NES are unaffected by the restriction and work fully on the student plan.

**Better models: `agent-shell` (installed, `ai.nix`).** `C-c a` opens a chat/agent buffer
with Claude Code (through `claude-agent-acp`, which uses the Claude subscription login) or
Antigravity (`agy acp`, Google login). Both speak ACP, so you need no API key and no
vterm. `agent-shell-antigravity-acp-command` is set to `("agy" "acp")` because the
package's default expects a separate `agy_acp_server.par` binary. Copilot still handles
inline completion and NES.

Other options in nixpkgs-unstable (not installed):

- `gptel` — backends for Anthropic, Gemini, OpenAI, Ollama, Kagi, Bedrock, plus
  `gptel-gh.el` (a Copilot backend, which would hit the same `auto`-only entitlement, so
  it is not a workaround). Per-buffer/per-request model choice.
- `aidermacs` — Emacs frontend to `aider`, multi-file agentic edits.
- `ellama` — Ollama, fully local.

**Billing gotcha worth remembering:** a Claude Pro/Max or Gemini Advanced *chat*
subscription is NOT API access. `gptel` needs an API key from console.anthropic.com or
aistudio.google.com, billed separately. The no-extra-cost routes are agent-shell's two agents
(above) or the Google AI Studio **free** Gemini API tier (no card). Any API key belongs in sops (`sops-nix` is already wired
here — see the mu4e mail secret for the pattern), never in the repo.

After editing config: `home-manager switch` then `systemctl --user restart emacs` (the `X-Restart-Triggers` on the unit does not reliably restart user services under home-manager — "Keeping old units" — so restart it yourself). Frame hooks only apply to frames created after the restart, so reopen your Emacs frame.

## Terminal (rio)

Terminal emulator is **rio** (`homes/common/apps/rio/`), replacing ghostty. Uses `pkgs.rio` (prebuilt; building from source is slow). Config in `programs.rio.settings` (dark side of the bar's paper palette — ink `#2b2a27` background, cream text, teal/coral/mustard accents; sway borders and bemenu use the same colors — IosevkaTerm Nerd Font, `opacity = 0.85`, `confirm-before-quit = false` so Mod+Q closes instantly). sway launches it (`Mod+Return`, default `terminal`).

- **Patched terminfo (`rio/terminfo.nix`).** rio's packaged terminfo lacks `Sync` (mode 2026) and `Tc` (truecolor) even though rio supports both at runtime → caused Emacs TTY ghost lines + washed-out colors. The module compiles a patched `rio` entry (`use=rio` + `Sync` + `Tc`) via `tic -x` and puts it first on `TERMINFO_DIRS`.
- **No custom keybinds:** `bindings.keys` is currently empty, so Ctrl+Left/Right word motion and Shift+Enter newline (claude-code) use rio's defaults. To add some back, the sequences are `\E[1;5D`/`\E[1;5C` and `\E\r`; note `with` is a Nix keyword — quote it as `"with"`.

## Claude Code

`homes/common/apps/claude/` enables home-manager's `programs.claude-code`, which puts
`pkgs.claude-code` on PATH. Before this it was only run from an ad-hoc `nix-shell`.

**Skills are managed and auto-discovered.** Drop a folder
`homes/common/apps/claude/skills/<name>/` containing a `SKILL.md` (frontmatter `name` +
`description`) and it is linked as `~/.claude/skills/<name>/` on the next switch — no
per-skill wiring. This uses the *attrset* form of `skills` (one link per skill), so
`~/.claude/skills/` stays a real directory and the CLI's own `synced/` skills keep working.
Never use the *path* form (`skills = ./skills;`): it replaces the whole directory with a
store symlink. Upstream skills are cherry-picked from pinned `fetchFromGitHub` sources in
the same module (`avsm/ocaml-claude-marketplace`, `obra/superpowers`) — read a skill before
adding it to a `pick` list, and bump `rev` + `hash` together to update.

Overlap is avoided on purpose (every skill description sits in context and competing ones
trigger at random): avsm's catch-all `ocaml` is left out in favour of our `ocaml-dev`, and
there is no own "lean code" skill because ponytail covers it.

**Plugins live in `~/.claude/skills/<name>/`** (personal plugins), so like skills they
never touch `settings.json`. Two ways in: `programs.claude-code.plugins` wraps a plugin in
a directory of symlinks to its source, and Claude Code then rejects any path the manifest
names (hooks, agents) with "Path escapes plugin directory". So **ponytail and egm are linked
straight to their pinned source with `home.file`**. Use that for any plugin whose
`plugin.json` lists files; `plugins.<name>` is fine for the rest. Check with
`claude plugin list`. Ponytail's hooks run with `node` (nodejs is in
`homes/lenny/packages.nix`). Don't also install a plugin via `/plugin install`, or it
loads twice. Via `plugins.<name>`: `local-lsp` (ours, generated in the module: ocamllsp, nixd, clangd,
pyright, tinymist, coq-lsp by bare name so dev shells / opam switches win), `guard`
(ours: a Bash PreToolUse hook, `danger-guard.sh`, blocking sudo, `rm -rf /`, curl|sh,
force-push, mkfs, dd — a speed bump, not a boundary), `claude-md-management` (pinned
`anthropics/claude-plugins-official`) and
`humanizer` (prose cleanup). The `claude-statusline` command (model, context, 5h/7d usage)
is installed, but a plugin can't set the status line, so it's wired by hand in the
unmanaged `~/.claude/settings.json`.

**Everything else is deliberately unset.** The module can also manage `settings`
(`~/.claude/settings.json`), `context` (`~/.claude/CLAUDE.md`),
`mcpServers` and `lspServers` — but each deploys a read-only store symlink into `~/.claude`,
which the CLI writes to itself (`/config`, memory, credentials, session state). Two
consequences if you turn them on: the switch fails on any pre-existing unmanaged file
(`~/.claude/settings.json` already exists), and `/config` can no longer save. Note
`settings.json` is only written when `settings != {}`, so a bare `enable = true` touches
nothing under `~/.claude`.

## OCaml / OxCaml

Dev toolchain lives in `homes/common/apps/ocaml/default.nix` (option `languages.ocaml.enable`, turned on in the laptop profile). It installs, **globally on PATH**, the OCaml tooling from nixpkgs — `ocaml`, `dune`, `utop`, `merlin` (`ocamlmerlin`), `ocaml-lsp` (`ocamllsp`), `ocamlformat`, `ocp-indent`, `menhir`, `findlib` — plus `opam` and the full native build toolchain (`gcc`, `gnumake`, `pkg-config`, `m4`, `rsync`, `unzip`, `git`, `patch`, `bubblewrap`).

The point of the native toolchain is that **you can compile OxCaml / OCaml / opam packages / dune projects from source, with no Docker.** `opam` builds everything locally against these tools. The **OxCaml compiler itself is intentionally NOT installed** — it is not in nixpkgs and does not build reliably under Nix; when you want it you build it via opam yourself:

```bash
opam switch create 5.2.0+ox --repos ox=git+https://github.com/oxcaml/opam-repository.git,default
```

but that is a manual, on-demand step — the module only guarantees the *packages needed to compile* are present, not the OxCaml compiler on PATH.

## Rocq

Toolchain lives in `homes/common/apps/rocq/default.nix` (option `languages.rocq.enable`, turned on in the laptop profile): `rocq`, `rocqchk` and `coq-lsp`, wrapped by `rocq-core.withPackages` so they find the stdlib without `ROCQPATH`. Rocq is built on its own OCaml 4.14 set, and the wrapped env's `bin/` also holds tools like `menhir`, so only those three binaries are linked into `home.packages`; don't add the env directly.

In Emacs, `.v` files open in Proof General's `coq-mode`, which finds `rocq` itself and handles stepping and goals. coq-lsp runs alongside through eglot for diagnostics, hover and completion, as eglot can't display its goals. The global coq-lsp is tied to Rocq 9.1, so a project pinned to another version should provide its own in its dev shell.

## Formatter

Uses `alejandra` (`nix fmt`). Always format before committing.
