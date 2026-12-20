# sway-dev &nbsp; [![bluebuild build badge](https://github.com/jesserobertson/sway-dev/actions/workflows/build.yml/badge.svg)](https://github.com/jesserobertson/sway-dev/actions/workflows/build.yml)

A personal [BlueBuild](https://blue-build.org) image: **Fedora Sway Atomic 44** plus a developer toolchain, codecs, 1Password and Proton apps. Built daily by GitHub Actions, signed with cosign, and published as `ghcr.io/jesserobertson/sway-dev:latest`.

It pairs with the dotfiles in [jesserobertson/dotfiles](https://github.com/jesserobertson/dotfiles): **the image provides the system, chezmoi provides everything in `$HOME`** (shell, editors, Rust, brews, the Sway/Waybar config and theming).

Tested on a Dell XPS 13 9380 (i5-8265U, UHD 620, 8 GB).

---

## What's in the image

Defined in [`recipes/recipe.yml`](recipes/recipe.yml).

| Area | What |
|---|---|
| Base | `quay.io/fedora-ostree-desktops/sway-atomic:44` (Sway, waybar, SDDM, podman, toolbox) |
| Dev tooling | distrobox, just, helix, git, chezmoi, fish, zsh |
| Build toolchain | gcc, gcc-c++, make, pkgconf, openssl-devel (the atomic base has no compiler) |
| Tauri builds | webkit2gtk4.1-devel, libappindicator-gtk3-devel, librsvg2-devel, libxdo-devel, curl, wget, file |
| Desktop | alacritty, foot, fuzzel, mako, swayidle, swaylock, kanshi, brightnessctl, grim, slurp, wl-clipboard, xdg-desktop-portal-wlr |
| Codecs | RPM Fusion, full `ffmpeg` (swapped for `ffmpeg-free`), GStreamer ugly/bad-freeworld/libav, `intel-media-driver` (VA-API) |
| Apps | 1Password desktop + `op` CLI (via `bling`), Proton Mail, Proton Pass (official RPMs, latest at each build) |
| Fonts | FiraCode and FiraMono Nerd Fonts (incl. *Propo* variants), Prompt |
| Homebrew | Bluefin-style install in `/home/linuxbrew` with auto-update timers |
| Flatpaks | Flathub enabled; Firefox, mpv, Flatseal, Loupe, Papers |
| System config | Staged automatic OS updates; bootloader (shim/GRUB) updated at every boot; SDDM login screen reads the desktop wallpaper from `/var/lib/sddm-wallpaper/` |

---

## New machine setup

### 1. Make the USB stick

On any machine, use **Fedora Media Writer** → *Download automatically* → Atomic desktops → **Fedora Sway Atomic**, at the release that matches `image-version` in the recipe (currently **44**).

### 2. Firmware (Dell: F2 at boot)

- **System Configuration → SATA Operation: AHCI.** Dells ship in *RAID On*, which hides the disk from Linux. (Switching this makes an existing Windows install fail to boot; that's expected if you're wiping it.)
- **Boot mode: UEFI**, legacy option ROMs off.
- **Secure Boot** can stay on.
- If the USB stick isn't offered at F12: use the non-Thunderbolt USB-C port, or enable **Thunderbolt Boot Support** and **Thunderbolt Pre-boot Modules** under *Thunderbolt Adapter Configuration*.

### 3. Install

1. **F12** at power-on (keep tapping, or Dell SupportAssist takes over) → the USB stick under *UEFI BOOT*.
2. **If the screen goes black after "Install Fedora"**: at the GRUB menu press `e`, replace `quiet` on the `linux` line with `nomodeset`, press `Ctrl+X`. *This is for the installer only* (see Troubleshooting: don't leave `nomodeset` on the installed system).
3. Installation Destination → the internal disk → **Reclaim space → Delete all**. Enable encryption if wanted.
4. Create your user and **make it an administrator** (puts it in `wheel`, which the login-screen wallpaper needs).
5. Begin Installation, reboot, remove the stick.

### 4. First boot

```bash
# Firmware/BIOS updates (Dell publishes to LVFS)
fwupdmgr refresh && fwupdmgr update

# Make sure shim/GRUB match the kernel before changing images
sudo bootupctl update
```

### 5. Rebase onto this image

The first rebase must be unverified, because the signing policy only arrives with the image:

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/jesserobertson/sway-dev:latest
systemctl reboot

rpm-ostree rebase ostree-image-signed:docker://ghcr.io/jesserobertson/sway-dev:latest
systemctl reboot
```

Check it:

```bash
rpm-ostree status                      # top deployment: ostree-image-signed:...sway-dev:latest
vainfo                                 # H.264/HEVC decode entries
ffmpeg -hide_banner -codecs | grep h264
fc-list : family | grep -i "firacode nerd"
which op 1password brew chezmoi hx alacritty proton-mail
cat /proc/cmdline                      # must NOT contain nomodeset
```

If `nomodeset` is there: `sudo rpm-ostree kargs --delete=nomodeset && systemctl reboot`.

### 6. 1Password

Launch 1Password (`Ctrl+Space` → 1Password), sign in, then **Settings → Developer**:

- **Use the SSH agent** (creates `~/.1password/agent.sock`)
- **Integrate with 1Password CLI**

```bash
op whoami && ls ~/.1password/agent.sock
```

### 7. Dotfiles, Rust and everything in `$HOME`

```bash
SSH_AUTH_SOCK=~/.1password/agent.sock chezmoi init --ssh --apply jesserobertson
```

The `SSH_AUTH_SOCK=` prefix is needed only this once (the shell config that sets it isn't there yet). 1Password will ask to approve the GitHub SSH key and the `op` reads for the git/AWS config templates. chezmoi's `run_` scripts then install, in order:

1. Homebrew packages from `packages/brewfile.tmpl` (finds the image's brew; casks are macOS-only and skipped)
2. **Rust** via rustup into `~/.local/share/cargo` (stable + nightly)
3. Crates from `packages/cratefile` via `cargo install` (uses the image's gcc)
4. pixi globals

This takes a while. Then log out (`Mod+Shift+e`) and back in, and check `echo $SSH_AUTH_SOCK` points at the 1Password socket.

Optional: `sudo usermod -s /usr/bin/fish $USER`.

### 8. Wallpaper and theme

```fish
wallpaper ~/Pictures/wallpapers/some-image.jpg
```

Run it at least once; until then sway has no wallpaper and the login screen shows the Fedora default. See [Theming](#theming).

### 9. Firmware hardening (optional)

Back in the BIOS: re-enable Secure Boot if it was turned off, and delete the stale *Windows Boot Manager* entry under *Boot Sequence*.

---

## Day-to-day

### Updates

- The image rebuilds daily at 06:00 UTC and on every push. The laptop stages updates in the background (`AutomaticUpdatePolicy=stage`); **reboot to apply**.
- Manually: `rpm-ostree upgrade && systemctl reboot`.
- Roll back a bad update: `rpm-ostree rollback && systemctl reboot`, or pick the previous entry at the GRUB menu (hold Shift or tap Esc after the Dell logo).
- Major Fedora release: bump `image-version` in the recipe and push.

### Where to install things

There's no `dnf` on the host: `/usr` is a read-only image.

| What | How |
|---|---|
| System packages, drivers, -devel libs | Add to `recipes/recipe.yml` and push; `rpm-ostree upgrade` |
| Quick experiment | `rpm-ostree install pkg` (layers on top; slows updates; remove later) |
| CLI tools | `brew`, `cargo install`, `pixi global` (add to the dotfiles' Brewfile/cratefile to keep) |
| GUI apps | Flatpak (`flatpak install flathub <id>`), or add to `default-flatpaks` in the recipe |
| Anything needing a mutable Fedora/Ubuntu | `distrobox create -i fedora:44 -n fedora` |

### What survives an image update

Everything outside `/usr`: your home folder (Rust toolchains, crates, dotfiles), `/home/linuxbrew`, Flatpaks, `/etc` changes (merged), `/var`, and kernel arguments. Only the base system is replaced. (A cargo-built binary may occasionally need a rebuild after a Fedora release bump changes a system library.)

### Keys (from the dotfiles' sway config)

| Keys | Action |
|---|---|
| `Ctrl+Space` / `Mod+d` | Launcher |
| `Mod+Enter` | Terminal (alacritty) |
| `Mod+Escape` | Lock screen |
| `Mod+Shift+q` | Close window |
| `Mod+s` / `Mod+w` / `Mod+e` | Stacked / tabbed / tiled |
| `Mod+Shift+c` | Reload sway |
| `Mod+Shift+e` | Log out |
| Caps Lock | Escape (Shift+Caps toggles Caps Lock) |

Full list: `grep bindsym ~/.config/sway/config`, `man 5 sway`.

### Docking

kanshi (`~/.config/kanshi/config`) turns the laptop panel off whenever an external monitor is connected and back on when undocked. Each profile also restarts swayidle with its own timeouts (`~/.local/bin/sway-idle`): docked locks after 20 min and turns the screen off after 30; on the laptop alone it's 5 and 10. Edit the numbers in that script. Fedora's default `20-swayidle.conf` is replaced by an empty file of the same name in `~/.config/sway/config.d/` so only one swayidle runs. Thunderbolt docks must be authorised once: `boltctl list`, then `boltctl enroll --policy auto <uuid>`.

---

## Theming

The `wallpaper` fish function (dotfiles: `fish/functions/wallpaper.fish`) drives everything:

```fish
wallpaper IMAGE     # set and theme
wallpaper -r        # random image from ~/Pictures/wallpapers
wallpaper           # show current
```

It copies the image into `~/Pictures/wallpapers`, points `~/.config/sway/wallpaper` at it, then runs **wallust** twice:

1. **`wallust-ansi.toml`**: an ANSI-ordered palette tinted by the image (red stays red, etc.) for terminal and editor base colours, so diagnostics and diffs stay meaningful.
2. **`wallust.toml`**: the image's own colours (+60 % saturation) for sway borders, waybar, tmux, swaylock, and the background/accent/syntax overlays in Helix, Neovim and Alacritty.

It then reloads sway, waybar, Helix (SIGUSR1) and tmux, and writes a 4K copy to `/var/lib/sddm-wallpaper/current.jpg` for the SDDM login screen (`wheel` can write there; SDDM can't read `$HOME`). Restart Neovim to pick up its palette.

Templates live in the dotfiles under `wallust/templates/`. Fallback colour files (`create_*`) mean everything starts cleanly before `wallpaper` has run.

### How each background is wired

| Screen | Set by | Reads |
|---|---|---|
| Desktop | dotfiles `sway/config`: `output * bg ~/.config/sway/wallpaper fill` | `~/.config/sway/wallpaper` (symlink the `wallpaper` function updates) |
| Lock screen (`Mod+Escape`, idle) | wallust template → `~/.config/swaylock/config` | `image=` absolute path of the current wallpaper, plus ring colours |
| Login screen (SDDM) | this image (recipe `script` module) | `/var/lib/sddm-wallpaper/current.jpg` |

The login screen needs system-side settings, because SDDM runs as the `sddm` user and can't read your home folder. The image does three things:

1. Writes `/usr/share/sddm/themes/03-sway-fedora/theme.conf.user` (Fedora's Sway SDDM theme):
   ```ini
   [General]
   background=/var/lib/sddm-wallpaper/current.jpg
   defaultBackground=<the theme's stock image>
   ```
   The theme falls back to `defaultBackground` if the file is missing or unreadable.
2. Creates the drop folder at boot with `/usr/lib/tmpfiles.d/sddm-wallpaper.conf`:
   ```
   d /var/lib/sddm-wallpaper 2775 root wheel -
   ```
   so members of `wheel` (admin users) can write to it without sudo.
3. Leaves the copying to the `wallpaper` function, which writes a downscaled (≤3840 px wide) `current.jpg`, mode 644, so the greeter loads quickly.

Checks if the login screen still shows the Fedora default:

```bash
cat /usr/share/sddm/themes/03-sway-fedora/theme.conf.user   # missing -> rpm-ostree upgrade
ls -ld /var/lib/sddm-wallpaper                              # missing -> sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/sddm-wallpaper.conf
id | grep -o wheel                                          # not in wheel -> sudo usermod -aG wheel $USER, log out/in
ls -l /var/lib/sddm-wallpaper/current.jpg                   # missing -> run wallpaper IMAGE
journalctl -b -u sddm | tail -20                            # why the greeter couldn't load it
```

---

## Troubleshooting

**`bad shim signature` / `you need to load the kernel first` at boot.**
The shim/GRUB in the EFI partition is older than the kernel's signing key. Atomic Fedora doesn't update the bootloader itself; this image does at every boot, but a machine that hasn't booted the image yet can still hit it. Fix: BIOS → disable Secure Boot → boot → `sudo bootupctl update` → reboot → re-enable Secure Boot. (`alloc magic is broken` from GRUB on the fallback entry is the same stale GRUB.)

**Black screen after GRUB on the installed system.**
Try `i915.enable_psr=0` first (`e` at GRUB, add to the `linux` line; make permanent with `sudo rpm-ostree kargs --append=i915.enable_psr=0`). Avoid `nomodeset`: it disables the Intel driver entirely.

**External monitor not detected, laptop screen shows as `unknown-1` in `swaymsg -t get_outputs`.**
`nomodeset` is on the kernel command line (sway is on the fallback framebuffer). `sudo rpm-ostree kargs --delete=nomodeset && systemctl reboot`. With the driver loaded the panel is `eDP-1`.

**Monitor shows as `Unknown Unknown Unknown` with only 640×480-type modes.**
EDID didn't come through the dock. Unplug/replug the monitor's cable at the dock (or power-cycle the monitor). If it persists: other dock port, `fwupdmgr get-updates` for dock firmware.

**`grub>` prompt instead of the menu.**
Tapping Esc too many times. Type `normal` (or `exit` to return to the Dell boot menu).

**Booted into Dell SupportAssist asking for a BitLocker key.**
The old Windows install failing after the AHCI switch. Cancel, power off, and use F12 to boot the USB stick or Fedora.

**wallust: `Not enough colors!`**
The `kmeans` backend with `lch` fails on two-tone images; the configs use `fastresize`. Override once with `wallust run -b fastresize IMAGE`.

**Build fails in GitHub Actions.**
Usually a package name that doesn't exist in Fedora (`dnf` reports `No match for argument`). Check with `gh run view --log-failed`. The laptop keeps running the last good image.

---

## Maintaining the image

- **Signing**: `cosign.pub` is committed; the private key is the `SIGNING_SECRET` repo secret (keep a copy in 1Password). Generate a new pair with `cosign generate-key-pair` and update both if it's ever lost (machines then need the unverified → signed rebase again).
- **Visibility**: the GHCR package must be **public** so machines can pull without logging in.
- **Changing the image**: edit `recipes/recipe.yml`, push, wait for the green build (~7 min), then `rpm-ostree upgrade` on the machine.
- **Schedule**: `.github/workflows/build.yml` (daily at 06:00 UTC).

## Verification

```bash
cosign verify --key cosign.pub ghcr.io/jesserobertson/sway-dev
```
