# SPEC: Tilefin System Image

## Purpose §spec:purpose

*Status: complete*

Tilefin is an immutable bootc/OSTree system image that provides a
keyboard-driven Wayland desktop on Nvidia hardware. It layers the Niri
tiling compositor, a Wayland session stack, and desktop applications on
top of Universal Blue's base-nvidia image.

The image provides desktop infrastructure only: compositor, session
management, display manager, theming, and system services. User tools
and development toolchains belong in distrobox containers or user-space
installers — not in the image.

## Base image §spec:base-image

*Status: complete*

`ghcr.io/ublue-os/base-nvidia:latest`

The image tracks `:latest` (current Fedora) rather than `:gts`
(Fedora N-1). The hyprland-ecosystem COPRs that supply `hyprlock`
and `hypridle` stopped building for N-1, leaving no source for two
packages the lock screen and idle management depend on, and
`cliphist` reaches Fedora proper only from 44. Tracking `:latest`
also makes a `bootc switch` from Bluefin a same-release operation.

The base image provides Fedora (bootc/OSTree), Nvidia open kernel
modules, nvidia-container-toolkit, Podman, distrobox, just/ujust,
Flatpak with Flathub, media codecs (ffmpeg/libva via negativo17),
XWayland, xdg-desktop-portal, and xdg-desktop-portal-gtk. It ships no
desktop environment or display manager.

Rationale: the previous base (`bluefin-dx-nvidia-open`) included GNOME,
Homebrew, Docker, Cockpit, ROCm, Samba/AD, and other packages the image
immediately removed or never used. Rebasing on base-nvidia eliminates
the install-then-strip cycle, reduces image size, and makes every
installed package an explicit choice.

## Image boundary §spec:image-boundary

*Status: complete*

The image shall contain only software that meets at least one of:

- Required before or during login (greetd, compositor, session wrapper).
- Required by the desktop session (waybar, clipboard, lock screen).
- A system service or kernel-level integration (libvirt, IOMMU, podman).
- Desktop applications tightly coupled to the session (file manager,
  terminal, polkit agent).
- A binary that configuration shipped in the image calls
  (§spec:image-ships-shell-tools, §spec:compose-provider).

Software that runs on demand with no session dependency belongs
elsewhere:

| Delivery | For |
| --- | --- |
| **Per-user tools** (`~/.local/bin`, via `ujust setup-user`) | Standalone command-line tools that nothing in the image refers to: vendor installers, upstream release binaries, and mise-managed clients (§spec:image-excludes-user-tools, §spec:k8s-clients) |
| **Userbox** (distrobox, pre-built OCI) | Dev toolchains that need a mutable distro userland |
| **Flatpak** | Sandboxed GUI apps |

## Niri compositor §spec:niri-compositor

*Status: complete*

The image installs a custom niri fork (niri-desaturate) from a GitHub
release RPM until the desaturate window rule merges upstream.

The session launches via a wrapper script (`niri-tilefin-session`) that
sets `SSH_AUTH_SOCK` before starting niri. A custom `.desktop` file
registers the session with greetd.

System-wide config lives at `/etc/niri/config.kdl`. Users override via
`~/.config/niri/config.kdl`.

Editors, browsers, and the Rove CNC controller (VS Code, Zen, Firefox,
Rove) open in a column 60% of the output's width, because the default
column is narrow enough that they were widened by hand every time.
Other applications keep niri's default. The
rule matches the app IDs those applications report on Wayland, which for
VS Code is `com.microsoft.VSCode` rather than its binary name.

## Wayland environment §spec:wayland-stack

*Status: complete*

The image provides a complete Wayland desktop environment:

- **Status bar**: Waybar with system-wide config at `/etc/xdg/waybar/`.
  Custom modules for update checking and notification indicators live at
  `/usr/share/tilefin/scripts/`.
- **Lock screen**: Hyprlock with system config at `/etc/xdg/hypr/`.
- **Idle management**: Hypridle with system config at `/etc/xdg/hypr/`.
- **Notifications**: Mako. No XDG fallback path — uses `/etc/skel/`.
- **Wallpaper**: swaybg.
- **Clipboard**: wl-clipboard, wl-clip-persist, cliphist.
- **Screenshots**: grim, slurp, wf-recorder.
- **App launcher**: Fuzzel.
- **Logout**: wlogout, nwg-bar, compositor-exit script.
- **Desktop portal**: xdg-desktop-portal-gtk (inherited from base image;
  portals.conf selects GTK backend over GNOME).

## Display manager §spec:display-manager

*Status: complete*

greetd with tuigreet provides graphical session login. The base image
enables `getty@tty1` (console login); greetd overrides this. Config at
`/etc/greetd/config.toml`.
A tmpfiles.d entry creates `/var/lib/greetd` at boot (the package's
tmpfiles.d only sets ownership, doesn't create the directory).

## Desktop applications §spec:desktop-apps

*Status: complete*

- **Terminal**: Ptyxis (GTK4, native distrobox integration).
- **File manager**: Thunar with gvfs, gvfs-smb (SMB shares), gvfs-fuse
  and tumbler. `gvfs-smb` and `gvfs-fuse` are named explicitly because
  the build installs with `install_weak_deps=False`.
- **Network files in Flatpak apps**: every gvfs mount shall have a local
  path under `/run/user/<uid>/gvfs`, which `gvfs-fuse` provides.

  *Why*: a Flatpak app reaches a file outside its sandbox through the
  document portal, which forwards only local paths. Without one, Thunar
  hands the app an `smb://` URI, and the Firefox and Zen Flatpaks cannot
  open it. Granting the browsers `xdg-run/gvfs` was rejected as the
  default because it widens every sandbox it touches.
- **Media**: mpv.
- **Polkit**: lxpolkit.
- **Utilities**: rofimoji, network-manager-applet, wdisplays.
- **Shell**: fish.
- **Flatpaks** (installed by `ujust setup-user`, not baked into image):
  Bitwarden, Firefox, Zen, Slack, Trayscale (§spec:tailscale),
  Ristretto, Ente Photos.

## Theming §spec:theming

*Status: complete*

adw-gtk3-dark for GTK 3/4. System-wide via `/etc/gtk-{3,4}.0/`. GTK 2
via `/etc/skel/.gtkrc-2.0`. Fonts: Fira Code, FontAwesome, Noto Emoji.

## System services §spec:system-services

*Status: complete*

Enabled at build time:

- `podman.socket` — container management.
- `libvirtd.socket` — VM management (socket-activated).
- `greetd.service` — display manager.
- `rpm-ostreed-automatic.timer` — auto-stage image upgrades.
- `tailscaled.service` — mesh VPN daemon (§spec:tailscale).

`linuxptp` ships `ptp4l.service` and `phc2sys.service`. Neither is
enabled: `ptp4l` needs a per-machine interface in `/etc/ptp4l.conf`
(§spec:ptp).

## Boot on a composefs root §spec:composefs-boot

*Status: complete*

The root filesystem is a read-only composefs overlay, enabled by the
base image's ostree configuration. Two consequences reach the boot.

### Root remount §spec:composefs-root-remount

`systemd-remount-fs.service` shall not run while `/` is read-only.

*Why*: the unit remounts `/` with the options in `/etc/fstab`, and the
overlay refuses every remount (`overlay: No changes allowed in
reconfigure`). Anaconda wrote a `/` entry into `/etc/fstab` on bootc
installs, and bootc's later cleanup marked it `ro` rather than removing
it, so on those machines the unit fails on every boot and every unit that
pulls in `local-fs.target` retries it. On one workstation an attempt hung
instead of failing. The unit has no start timeout, so boot stopped, and
because the journal flush is ordered after it, the hung boot left no
persistent log. Removing the `/` line ended the hangs.

The image cannot edit a machine's `/etc/fstab`, so it skips the unit on a
read-only root instead. The condition reads the mount state, so a
writable root still remounts as before. On a read-only root it also
skips any other fstab entry the unit owns, such as `/usr` or an API
filesystem; the image ships none.

Upstream, Anaconda stops writing the `/` entry for ostree and bootc
installs (rhinstaller/anaconda#7393), while the cleanup for existing
installs is still open (bootc-dev/bootc#971). The skip stays until
existing installs carry no `/` entry.

### Console log level §spec:console-loglevel

Once the system is up, the kernel shall print only errors and worse to
the console. Kernel warnings otherwise land on the greeter's tty, since
the greeter runs on the console (§spec:display-manager), and a device
whose driver never finishes probing prints one there during login. The
journal keeps every level, and early boot output is unchanged because the
level applies when `systemd-sysctl` runs.

The level shall also be applied after Plymouth quits. Plymouth suspends
console logging when it starts in the initrd, before `systemd-sysctl`
runs, and resuming restores the level saved at suspension, which is the
kernel default of 7. Without the second application, the greeter's tty
shows warnings again from the moment Plymouth quits.

## Virtualization §spec:virtualization

*Status: complete*

Full KVM/QEMU/libvirt stack for Windows VM hosting with Looking Glass
GPU passthrough support:

- libvirt, qemu-kvm, virt-manager, virt-install.
- edk2-ovmf (UEFI firmware), swtpm (TPM emulation for Windows 11).
- looking-glass-client (low-latency framebuffer for a passed-through
  GPU, §spec:looking-glass-client).
- virtiofsd (fast file sharing).
- Polkit rule: wheel group can manage VMs without extra groups.
- IOMMU kernel arg `intel_iommu=on` via `bootc kargs.d`, with
  `iommu=pt` beside it for GPU-direct packet I/O (§spec:iommu-mode).
  The AMD IOMMU enables itself and needs no argument. Passthrough works under `pt`, because `vfio-pci`
  gives a guest's device a translated domain of its own.

## GPU passthrough to a local VM §spec:gpu-passthrough

*Status: complete*

### Problem

Some workloads run only on Windows and need a real GPU: Autodesk Fusion
has no Linux client, and Windows guests get almost no 3D acceleration
from an emulated display. §spec:virtualization installs the stack for
passing a GPU through to a guest, but on a single-NVIDIA-GPU host the
stack does not yield a working setup:

- The host desktop and the host's own processes hold the NVIDIA GPU, so
  libvirt cannot detach it for a guest.
- The packaged Looking Glass client dies with `SIGILL` on any CPU
  without AVX-512 (§spec:looking-glass-client), so there is no way to
  see the guest except a second cable and a monitor input switch.
- Confined QEMU cannot open Looking Glass's shared memory, and the guest
  log directory does not exist with a label `virtlogd` may write.
- On hosts whose IOMMU addresses fewer bits than the CPU, a guest with a
  passed-through GPU and Looking Glass shared memory either aborts at
  start or hangs in firmware (§spec:guest-address-width).
- A guest that grabs the keyboard leaves no way back to the desktop
  short of switching virtual terminals.

Each failure was met and worked around by hand on an Intel Raptor Lake
host with an RTX A6000. This section turns those workarounds into the
image's behavior.

### Design

The host desktop runs on the integrated GPU. The NVIDIA GPU belongs to
the host while no guest uses it and moves to a guest for that guest's
lifetime, so CUDA and media work keep the GPU whenever the VM is off.
Looking Glass shows the guest's GPU output in a window on the host
desktop through shared memory, and SPICE carries keyboard and mouse.

The image carries the mechanism, and the machine carries the choice.
Which GPU drives the desktop and which one a guest may take is a
per-machine designation that `ujust` writes (§spec:passthrough-setup).
No PCI address appears in the image. Machines without a designation
behave as before, which keeps every piece below inert on a host that
never passes a GPU through.

*Rejected: single-GPU passthrough*, where the host's only GPU goes to the
guest and the host desktop stops. It ends the host session for the
guest's lifetime and leaves Looking Glass nothing to draw with.

*Rejected: streaming the guest (Sunshine and Moonlight, RDP)* as the
local display path. A streamed picture is compressed, which degrades
thin CAD lines and text, and adds latency. Looking Glass copies frames
uncompressed through shared memory. Streaming remains the tool for
reaching a guest from another machine; Looking Glass works only on the
machine that runs the guest.

#### GPU handover §spec:gpu-handover

A libvirt hook releases the host's NVIDIA GPU before a guest that passes
it through starts, and restores it after that guest stops. libvirt moves
each managed host device to `vfio-pci` and back; the hook only makes the
GPU releasable.

- Before a guest starts, when the guest passes through a device the
  `nvidia` driver owns, the hook shall unload the NVIDIA kernel modules.
- When a process holds an NVIDIA device node, so that the modules cannot
  unload, the hook shall refuse the start, name the holding processes in
  the error libvirt reports where it can read them, and leave the GPU
  with the host.
- When the release fails partway, the hook shall restore the host state
  before it reports the failure, so a failed start never strands the GPU
  unbound.
- After a guest that took the GPU stops, the hook shall load the NVIDIA
  modules.
- The hook shall manage no services.
- For a guest without such a device, the hook shall do nothing.
- Each release, refusal and restore shall produce one log line with the
  domain name in a field.

*Why unload the modules rather than unbind one device*: unloading is the
path that works on the NVIDIA driver without depending on how cleanly it
tolerates hot unbind with modesetting loaded. It takes every NVIDIA GPU
from the host, so the hook assumes one NVIDIA GPU per host. A host with
two needs per-device unbinding, which this section does not cover.

*Why refuse instead of killing holders*: the holders are the user's
applications. A start that fails with their names is recoverable; a
start that kills them is not.

*Why release first and look for holders only on failure*: a successful
unload proves nothing holds the GPU, so a normal start reads no other
process's `/proc`. Scanning every process on every start touched every
SELinux domain on the host and logged a denial for each.

*SELinux*: libvirt runs hooks in the daemon's domain, `virtqemud_t`,
which runs permissive on Fedora 44. Fedora's policy does not yet let that
domain execute a hook at all, so no hook works there enforcing until
Fedora extends the policy, and the image does not try to grant hook
execution itself. What the image does constrain is its own hook's
privileged work. `modprobe` from the hook transitions to `kmod_t`, the
domain the policy already gives module loading, instead of the daemon
domain gaining module loading. Managing `nvidia-persistenced` from the
daemon would need rights to start and stop systemd units, so the hook
leaves services alone and §spec:passthrough-setup masks
`nvidia-persistenced` on passthrough machines. The holder scan reads
other processes' `/proc` only on the refusal path; where policy denies
those reads, the refusal stands without names.

#### Looking Glass client §spec:looking-glass-client

The image shall ship a Looking Glass client built from the pinned
upstream release B7, compiled without host-CPU tuning. The client and
the guest's Looking Glass host application shall come from the same
release, because the two speak a release-specific protocol; the guest
installs the B7 host from the Looking Glass downloads page.

*Why build in the image*: upstream's build defaults to
`OPTIMIZE_FOR_NATIVE`, which compiles for the build machine's CPU. The
COPR package keeps that default and builds on machines with AVX-512, so
its client executes AVX-512 instructions in a static initializer and
dies before `main()` on any CPU without them, which includes Intel
desktop parts from 12th generation on (pgaskin/rpms#3). CI runners
carry AVX-512 as often as not, so the flag stays off in the image's own
build as well.

*Why B7*: B7 is the newest final release. B8 brings a guest-side virtual
display that removes the need for a dummy plug, but it exists only as a
release candidate and is protocol-incompatible with B7. The image moves
to B8 when it is final.

The client shall appear in application launchers through a desktop entry
and the upstream logo. The entry names the client generically: it
displays any local guest that runs a Looking Glass host, not a
particular VM.

The image shall ship a client default whose escape key exists on common
keyboards. The escape key releases keyboard and mouse capture and,
held, prefixes the client's own shortcuts. The client swallows the
escape key and every key pressed while it is held, so the key cannot be
a modifier a guest needs, such as either Ctrl or Alt, and cannot be a
chord. The upstream default, Scroll Lock, is absent from many keyboards,
which leaves no way to release capture.

A lone tap of the Windows key shall open the guest's Start menu. B7 sends
keys through SPICE, and its key table writes extended keys (Windows,
Right Ctrl, arrows) as `0xE0xx` while the SPICE library it bundles reads
`0x100` plus the code. Every extended key then reaches the guest with a
stray key release attached. Most keys tolerate that; Windows opens Start
only when nothing else happens between a Windows key press and its
release, so the stray release cancels it. The image patches the bundled
library to send the `E0` sequences a keyboard sends. Upstream moved key
input off SPICE after B7 and declined the B7 fix (gnif/LookingGlass#1341),
so the patch lives in the image's build and goes away with B8.

#### Passthrough SELinux labels §spec:passthrough-selinux-labels

- `/dev/shm/looking-glass` shall carry `svirt_tmpfs_t` from boot. The
  package's tmpfiles rule creates it as `tmpfs_t`, which confined QEMU
  (`svirt_t`) may not open, and the guest then fails to start with
  `can't open backing store /dev/shm/looking-glass`. A guest's MCS
  categories dominate the file's `s0` level, so every guest on the host
  and the unconfined client can open the same file.
- `/var/log/libvirt/qemu` shall exist from boot with `virt_log_t`. The
  image ships no content under `/var`, so the directory appears on
  demand with the generic `var_log_t`, and `virtlogd` then refuses to
  open a guest's log, which fails the guest's first start.

#### Guest address width §spec:guest-address-width

On a host whose IOMMU addresses fewer bits than the CPU's physical
address width, a passthrough guest shall see a physical address width no
wider than the IOMMU's, and its firmware's 64-bit PCI window shall hold
the passed-through GPU's largest BAR.

*Why*: a guest using the host CPU model inherits the CPU's physical
address width (46 bits on Raptor Lake), and OVMF places 64-bit BARs near
the top of that space. VFIO maps every RAM-backed guest region into the
passed-through device's IOMMU domain so the device can reach it, which
includes the Looking Glass shared memory. The client-platform IOMMU
addresses 39 bits (512 GiB), the mapping fails, and QEMU aborts in
`vfio_container_region_add` as the firmware programs the BAR. Limiting
the guest to 39 bits brings the BARs below the IOMMU limit. OVMF then
falls back to a fixed 64-bit window too small for a 64 GiB GPU BAR and
hangs before it draws anything, so the window grows with it: 128 GiB
fits an RTX A6000's BAR1, guest RAM and the small BARs inside 512 GiB.

These are properties of a guest's definition, not of the image. The
image does not own a user's VMs, so §spec:passthrough-setup detects the
mismatch and applies the settings to a named guest on confirmation.
libvirt reserves the `opt/ovmf/` prefix in its `fwcfg` sysinfo, so the
firmware window travels as a QEMU command-line argument in the domain.

#### Desktop leaves the passthrough GPU alone §spec:passthrough-desktop-gpu

On a machine with a passthrough designation:

- niri shall render on the integrated GPU and shall not open the
  designated GPU, selected by stable device paths rather than `cardN`
  or `renderDN` numbers, which change between boots.
- The session shall not export NVIDIA rendering variables, whatever is
  cabled to the designated GPU (§spec:gpu-detection).
- Desktop applications shall not open the designated GPU through their
  EGL or Vulkan loaders. A loader that enumerates every GPU opens the
  NVIDIA device nodes, which then block the handover
  (§spec:gpu-handover); GTK 4 applications on Vulkan and Firefox's media
  decoder both do. CUDA does not go through these loaders, so host CUDA
  work keeps the GPU while no guest holds it.
- Flatpak applications shall get the same loader settings through a
  global override in each Flatpak installation. A Flatpak inherits the
  session's variables, but the session's EGL vendor file is a host path
  that the sandbox's `/usr` lacks. glvnd then probes every GPU, so a
  Flatpak browser's media decoder holds the NVIDIA device open. The
  override names the Mesa vendor file at its sandbox path.

The designation reaches niri through an optional include at the end of
the image's niri config, so machines without a designation read no
extra file and a user config that includes the system config inherits
it.

*Why a designation, not detection*: whether a GPU drives the desktop
cannot be read from connectors. A passed-through GPU often has a cable to
a second monitor input, both as Looking Glass's capture target and as a
fallback view of the guest, and it reports that monitor as connected
while it belongs to the host.

Changing which DRM devices niri has open takes effect at the next
login. niri applies config reloads live, and a reload that removes a DRM
device crashes `xwayland-satellite` 0.8.3, closing every X11 client.

#### Keyboard grab escape §spec:keyboard-grab-escape

niri shall bind a key that toggles keyboard-shortcut inhibition and that
no client can inhibit. Looking Glass in capture mode, and any VM viewer
or remote desktop, inhibits niri's shortcuts while it holds the
keyboard. When such a client hangs or its own release key is
unreachable, that bind is the only way back to the desktop without
switching virtual terminals. The binding is Mod+Shift+Escape, because the
image binds Mod+Escape to the launcher.

#### Looking Glass workspace §spec:looking-glass-workspace

On a machine with a passthrough designation, the Looking Glass client
shall open fullscreen and focused on a named workspace, with a bind to
reach it. The workspace, rule and bind travel in the per-machine niri
include (§spec:passthrough-desktop-gpu), because niri keeps a named
workspace even while it is empty, and machines that never run a guest
should not carry one.

*Why*: Looking Glass scales and letterboxes the guest's picture; it does
not resize the guest, whose resolution follows the display attached to
the passed-through GPU. A tiled column only shrinks that picture.
Resizing also fights input capture: niri resizes through key binds,
which capture inhibits, and resizing a captured client has left its
input stuck. A dedicated fullscreen workspace removes resizing from the
normal flow.

#### Per-machine setup §spec:passthrough-setup

`ujust setup-gpu-passthrough` prepares a machine and reports what
remains. It shall:

- Refuse while P2P PCIe mode is set (§spec:p2p-pcie-exclusion).
- Report whether the integrated GPU is the boot GPU, and name the
  firmware setting when it is not (on MSI boards, Initiate Graphic
  Adapter set to IGD). The boot GPU owns the console and the greeter.
- Report the IOMMU group of the GPU to pass through and the devices it
  shares, and refuse a group that holds devices other than the GPU's own
  functions.
- Write the passthrough designation (§spec:passthrough-desktop-gpu) on
  confirmation.
- Write the Flatpak loader overrides (§spec:passthrough-desktop-gpu) to
  the system and user installations on confirmation
  (§spec:flatpak-override-scope).
- Mask `nvidia-persistenced` on confirmation. It holds the NVIDIA
  device open, which blocks the handover (§spec:gpu-handover). The
  driver package's udev rule starts it whenever an NVIDIA GPU appears,
  through `SYSTEMD_WANTS`, and that start ignores a disabled unit, so
  only a mask keeps it stopped.
- Add the invoking user to the `looking-glass` group, which owns the
  shared-memory file.
- Compare the IOMMU's address width with the CPU's, and when it is
  narrower, print the guest settings §spec:guest-address-width requires
  and apply them to a guest the operator names, only on confirmation.

The recipe shall never reboot and shall change nothing the operator has
not confirmed. Its changes take effect at the next login.

*Cost of masking nvidia-persistenced*: persistence mode keeps the
driver's GPU state initialised while no client holds the GPU. Without it
the first CUDA client after an idle period waits for the driver to bring
the GPU up. On a passthrough machine the GPU leaves the host whenever a
guest runs, so the state persistence keeps does not survive that anyway.

#### Host sleep and shutdown §spec:passthrough-host-power

A running guest shall not ride through host sleep or be cut off by host
shutdown.

- While a guest holds the passed-through GPU, the host shall refuse to
  sleep, whatever requests it: the idle auto-suspend
  (§spec:auto-suspend), a key, or a command. Sleep becomes possible
  again within seconds of the last such guest stopping.
- On host shutdown, the host shall ask every running guest to shut down
  and wait for it, and power a guest off only once a timeout passes, so
  shutdown never hangs on a guest.
- The host shall not start guests at boot.

*Why block sleep*: suspend to RAM cuts the GPU's power while the guest,
frozen with the rest of the host, holds it. The guest's driver finds the
GPU reset on resume. Over one 27-minute S3 cycle with a Windows guest,
VFIO restored the device without complaint on the host, and the guest's
NVIDIA driver logged four `nvlddmkm` Event 153 errors as it reset the GPU.
It recovered with nothing rendering; with work in progress the same reset
loses it. Suspending the guest along with the host would need the guest
to give up the GPU cleanly, which a guest agent cannot promise for a
passed-through device.

*Why the handover markers carry it*: the handover hook already keeps one
marker per guest that took the GPU (§spec:gpu-handover), so the guard
follows exactly the guests that matter and needs no knowledge of VM
names. A guest without a passed-through GPU does not block sleep.

*Why shut guests down rather than save them*: libvirt's default on host
shutdown saves each guest's memory to disk and restores it at boot.
libvirt refuses that for a guest with a passed-through device, whose
state lives partly on the device. A clean guest shutdown is the outcome
that survives. The timeout is long because Windows can spend minutes
finishing updates on its way down. Starting guests at boot is off
because a passthrough guest takes the GPU from the host the moment it
starts, which is the operator's call.

#### VM power recipe §spec:vm-power-recipe

`ujust vm` starts, stops and reports a VM on the system libvirt
connection, so the daily cycle of a passthrough guest needs neither
virt-manager nor `virsh` syntax. The system connection is the one that
holds guests with passed-through devices.

- `ujust vm status` shall print the VM's name and state; it is the
  default action.
- `ujust vm start` shall start a stopped VM and leave a running one
  alone. When libvirt refuses the start, the recipe shall show libvirt's
  error, which carries the processes §spec:gpu-handover names, and exit
  non-zero.
- `ujust vm stop` shall ask the guest to shut down and wait for it. When
  the guest has not stopped within the wait, the recipe shall exit
  non-zero and name the forcing command; it shall never force on its
  own, because a forced stop can lose the guest's unsaved work.
- `ujust vm stop --force` shall power the VM off at once.
- With no name given, the recipe shall act on the only defined VM,
  offer a choice of VMs when several exist and it runs at a terminal,
  and otherwise ask for a name. No VM name appears in the image.
- After a start, when the guest carries Looking Glass shared memory, the
  recipe shall point the operator at Looking Glass.

GPU handover happens in the libvirt hook, not in the recipe, so a VM
started from virt-manager or `virsh` behaves the same way.

#### Out of scope

- *Creating the VM.* ISO, disk size and CPU count are personal choices,
  so the README documents a procedure (UEFI with Secure Boot, emulated
  TPM 2.0, virtio storage and network, managed PCI host devices for the
  GPU's functions, IVSHMEM for Looking Glass, no emulated display once
  Looking Glass works) instead of a recipe. The procedure also documents
  regaining control when Looking Glass is unavailable: a monitor cabled
  to the passed-through GPU shows the guest but carries no input, and
  input reaches the guest only through SPICE, so recovery restores an
  emulated display for virt-manager's console and restarts the guest.
- *A 3Dconnexion SpaceMouse in the guest without a dedicated receiver.*
  3Dconnexion's receiver presents every paired device as one USB device,
  and USB passthrough moves whole devices, so a SpaceMouse paired with a
  CAD mouse cannot go to the guest alone. A cable or a second receiver
  dedicated to the guest works with ordinary USB passthrough. A virtual
  HID device built from the host's receiver is possible with the
  kernel's USB gadget support and remains future work.

## Wayland environment config §spec:wayland-config

*Status: complete*

- Electron apps forced to native Wayland via
  `/etc/environment.d/electron-wayland.conf`.
- Flatpak overrides enable the Wayland socket and the Electron Wayland
  flags in both Flatpak installations (§spec:flatpak-override-scope).

### Flatpak overrides apply per installation §spec:flatpak-override-scope

Flatpak reads overrides from the installation an application belongs to.
`/var/lib/flatpak/overrides/global` covers the system installation and
`~/.local/share/flatpak/overrides/global` covers the per-user one. The
system file does not reach a `--user` install.

`build.sh` writes the system copy. §spec:ujust-setup-user installs
Flatpaks with `--user`, so it writes the same overrides to the user
installation; without them Electron applications fall back to XWayland
and lose fractional scaling.

`setup-user` applies the overrides through `flatpak override --user`
rather than writing the file. The command merges into an existing global
file, so re-running the recipe preserves per-user grants added by hand.
The calls sit outside the app-selection branch — an override applies to
applications installed later, not only to the ones chosen in that run.

## XDG user directories §spec:xdg-user-dirs

*Status: complete*

### Problem

`xdg-user-dirs` reaches most Fedora systems through a desktop
metapackage. base-nvidia pulls no desktop environment, so the package
was absent and `~/.config/user-dirs.dirs` never got written.

Flatpak resolves `--filesystem=xdg-download` and its siblings through
GLib's special-directory lookup, which reads that file. With the file
missing the token resolves to nothing and Flatpak skips the bind mount
without an error. Firefox and Bitwarden request `xdg-download`; neither
received a writable directory. Creating `~/Downloads` by hand does not
help — the config file, not the directory, is what the lookup consults.

Applications that request no filesystem access, such as Signal, see an
empty tmpfs at `$HOME`. Files saved there vanish when the application
exits.

### Design

`xdg-user-dirs` joins `SYSTEM_UTILS`. The package ships
`/etc/xdg/user-dirs.defaults` naming the eight standard directories —
Desktop, Downloads, Templates, Public, Documents, Music, Pictures,
Videos — and `xdg-user-dirs-update`, which creates them and writes
`~/.config/user-dirs.dirs`.

The image keeps the packaged defaults unedited. A trimmed set would
reproduce the original failure for whichever token got dropped, and the
directories are cheap. `~/Pictures` in particular backs the niri
`screenshot-path` in §spec:niri-compositor.

### The packaged unit runs the update §spec:xdg-user-dirs-session-hook

The package ships `xdg-user-dirs.service`, wired
`WantedBy=graphical-session-pre.target`, and an autostart entry that
sets `X-systemd-skip=true` to defer to it. The session activates that
target (§spec:session-targets), so the unit runs on its own and the
image adds no hook of its own.

`xdg-user-dirs-update` merges new defaults into an existing
`user-dirs.dirs` and leaves current entries alone, so it is safe on
every login.

### Flatpak grants stay per-application §spec:xdg-user-dirs-no-blanket-grant

The image adds no blanket `--filesystem=home` override. Applications
declaring `xdg-download` gain a real shared directory from this change
alone. An application declaring no filesystem access, such as Signal,
needs an explicit per-application override or a file-chooser portal;
that grant is a user decision, not an image default.

## Session targets §spec:session-targets

*Status: complete*

### Problem

greetd ran `niri-tilefin-session`, which ended in `exec niri --session`.
That starts the compositor and imports the session environment, but it
never enters `niri.service`, so `graphical-session-pre.target`,
`graphical-session.target` and `xdg-desktop-autostart.target` all stayed
inactive.

Packages wire session-scoped units to those targets. With the targets
inactive the units never ran, and nothing reported an error:

- `xdg-user-dirs.service` (`WantedBy=graphical-session-pre.target`) —
  see §spec:xdg-user-dirs.
- `xdg-desktop-portal.service` — Fedora 44 carries
  `Requisite=graphical-session.target`, so D-Bus activation fails
  outright and every sandboxed file chooser falls back to an in-sandbox
  dialog that can only see the sandbox.
- Every `/etc/xdg/autostart` entry admitting this desktop.

The image had absorbed the gap one workaround at a time: hypridle
started from `spawn-at-startup`, `nm-applet` and `lxpolkit` respawned
from niri config rather than their autostart entries, and an
`xdg-user-dirs-update` call bolted into the session wrapper. Each
compensated for the same missing mechanism, and the next package to
assume a conventional session would have needed a fourth.

### Design

`niri-tilefin-session` ends in `exec niri-session`. That script imports
the environment, then runs `systemctl --user --wait start niri.service`.
`niri.service` declares `BindsTo=graphical-session.target` with
`Wants=graphical-session-pre.target` and `Wants=xdg-desktop-autostart.target`,
so all three targets activate in order. `RefuseManualStart=yes` on the
two systemd-owned targets blocks manual starts, not dependency-driven
ones.

The wrapper keeps its own work — the Bitwarden `SSH_AUTH_SOCK` and the
§spec:gpu-detection probe — ahead of the `exec`. `niri-session` re-execs
through a login shell, and exported variables survive that.

On exit, `niri-session` stops the session through `niri-shutdown.target`
rather than leaving the targets active.

### Autostart entries replace compositor spawns §spec:session-targets-autostart

`systemd-xdg-autostart-generator` translates `OnlyShowIn` and
`NotShowIn` into an `ExecCondition=`, so each entry decides for itself
whether it admits `XDG_CURRENT_DESKTOP=niri`. Duplication is the risk
worth naming: an entry that admits niri and is also listed
`spawn-at-startup` runs twice.

- `nm-applet` (`NotShowIn=KDE;GNOME`) admits niri, so the
  `spawn-at-startup` entry is removed.
- `lxpolkit` (`OnlyShowIn=LXDE`) does not, so it stays in niri config.
- The gnome-keyring entries (`OnlyShowIn=GNOME;Unity;MATE`) do not run,
  leaving §spec:credential-storage on D-Bus activation and the Bitwarden
  agent in sole possession of `SSH_AUTH_SOCK`.
- `mako`, `waybar` and `swaybg` ship no autostart entry and stay in niri
  config.

## Shell configuration §spec:shell-config

*Status: complete*

### Tool aliases §spec:tool-aliases

`/etc/profile.d/tool-aliases.sh` (bash) and
`/etc/fish/conf.d/tool-aliases.fish` (fish) provide aliases and shell
hooks for CLI tools: bat, eza, zoxide, starship, direnv, and mise. The
first five ship in this image (§spec:image-ships-shell-tools); mise
arrives from `ujust setup-user`. All entries are guarded (`command -v`
in bash, `command -sq` in fish) and silently skipped when the tool is
absent.

### User-local bin directory in PATH §spec:user-local-bin-path

`/etc/profile.d/local-path.sh` (bash) and
`/etc/fish/conf.d/local-path.fish` (fish) prepend `~/.local/bin` to
`PATH`. The path expands per-user at shell startup. Both scripts are
idempotent — bash guards against duplicate entries, fish uses
`fish_add_path`.

Rationale: userbox exports (§spec:skel-userbox-ini) and native
installers (§spec:ujust-setup-user) place binaries in `~/.local/bin`.
Without this PATH entry, those binaries are unreachable from interactive
shells.

## Userbox — move user tools to distrobox §spec:userbox

*Status: complete*

### Problem

The image baked in 8 user tools with no session-startup dependencies:
`gh`, `chezmoi`, `direnv`, `zoxide`, `starship`, `eza`, `bws`,
`antigravity`. Including them caused image rebuilds for tool updates and
blurred the boundary between OS and personal environment.

The move turned out to apply to only part of that set, which is what the
Design below records: a tool the image's own shell configuration depends
on cannot leave the image without breaking the configuration that stayed
behind.

### Design

User tools move to a pre-built OCI container image consumed by
distrobox. The container is ephemeral — recreated from the image on
each login via a systemd user unit. No drift from the declaration.

See [repentsinner/userbox](https://github.com/repentsinner/userbox) for
the Containerfile and CI. This repo covers only the image-side changes.

The move applies to tools carrying no image-side configuration. Tools
that `tool-aliases.{sh,fish}` aliases or hooks stay in the image
(§spec:image-ships-shell-tools); exporting those from the userbox broke
the prompt and the direnv hook. The rebuild-churn argument holds for the
remaining tier (§spec:image-excludes-user-tools).

Three repos, three concerns:

| Repo | Contains | Lifecycle |
| --- | --- | --- |
| **tilefin-nvidia-open** | OS image, ujust recipes, shell aliases, skel default | Rare |
| **repentsinner/userbox** | Containerfile for the dev toolchain image | Frequent |
| **chezmoi dotfiles** | `.ini`, systemd unit, shell config | Personal |

#### Bootstrap and graceful degradation

The userbox `.ini` comes from three layers of the same file, each more
specific than the last:

1. **Skel default** — the image ships
   `/etc/skel/.config/distrobox/userbox.ini` with a default image path.
   Every new user account gets a working `.ini` at account creation.
2. **ujust override** — `ujust setup-user [image]` accepts an optional
   image argument, rewrites the `.ini`, and runs assembly. It also
   installs the per-user tools, chezmoi among them
   (§spec:ujust-setup-user). Useful for first boot or switching images.
3. **Chezmoi steady-state** — once the userbox is running, chezmoi owns
   the `.ini` going forward. Changes flow from dotfiles.

All shell aliases and hooks are guarded with `command -v`. A system
with no userbox functions normally and lacks only the toolchains the
userbox carries.

### Image ships shell-integration tools §spec:image-ships-shell-tools

The image installs `bat`, `eza`, `zoxide`, `direnv`, and `starship`,
alongside `rbw` and `pinentry`. `starship` comes from the
`atim/starship` COPR; the rest are Fedora packages.

Rationale: `tool-aliases.sh` and `tool-aliases.fish` ship in this image
and depend on these binaries. Sourcing the configuration from the image
while the binaries arrive from a distrobox export splits one contract
across two lifecycles, and the export wrappers break it outright. An
exported wrapper runs the binary inside the container, so `starship`
reads the container's own `/run/.containerenv` and prints a container
marker in host shells, and `direnv hook` emits `/usr/bin/direnv` — a
path the host does not have, raising an error at every prompt.
Configuration and binary shall share a lifecycle.

`rbw` joins them because `.envrc` files call it to export
per-organization tokens; reachable only inside the userbox, it exports
nothing in a host shell and does so silently. `pinentry` is named
explicitly because the build installs with `install_weak_deps=False`.

### Runtime libraries for vendored binaries §spec:host-runtime-libs

The image installs `libatomic`. Tools that ship their own prebuilt
binaries link against it: `pyright` downloads a Node runtime that dies
with `error while loading shared libraries: libatomic.so.1`, so
`uv run pyright` cannot run on the host without it. It is the only
missing dependency of that runtime, and 37 KB installed.

Rationale: a Python project managed by `uv` needs nothing else from the
system to typecheck. Absent this library the host looks incapable of
running the project's own toolchain, which argues for moving development
into a container that has it — a large answer to a small gap.

### Image excludes fast-moving user tools §spec:image-excludes-user-tools

The image does not install `gh`, `chezmoi`, `bws`, or `antigravity`.
Native installer tools (Claude Code, uv, mise) are also not in the
image. `ujust setup-user` installs this tier per-user into
`~/.local/bin` (§spec:ujust-setup-user), where a tool updates without an
image rebuild.

### Shell aliases degrade gracefully §spec:aliases-degrade-gracefully

Every alias and shell hook in `tool-aliases.sh` is guarded with
`command -v`. When a tool is absent (no userbox, or userbox not yet
assembled), the alias is silently skipped. No `command not found`
errors on a fresh system.

### Shell hooks for both bash and fish §spec:shell-hooks-bash-fish

`tool-aliases.sh` and `tool-aliases.fish` include guarded hooks
for direnv, zoxide, and starship in both shells. Both files are
system-wide (`/etc/profile.d/` and `/etc/fish/conf.d/`), so no
chezmoi-managed fish config is required for these tools.

### Skel default userbox.ini §spec:skel-userbox-ini

The image ships `/etc/skel/.config/distrobox/userbox.ini`. Every new
user account receives a working distrobox declaration at account
creation.

```ini
[userbox]
image=ghcr.io/repentsinner/userbox:latest
nvidia=true
pull=true
replace=true
start_now=true
exported_bins="/usr/bin/fvm"
exported_bins_path="~/.local/bin"
```

`nvidia=true` matches the base image (`base-nvidia`), which ships Nvidia
open kernel modules and the container toolkit. The userbox inherits GPU
access for tools that need it.

`fvm` is the only binary the host needs from the userbox: it drives a
Flutter toolchain that lives in the container. The shell tools shall not
appear here — `distrobox assemble` re-exports every entry, and the
wrappers would shadow the image's own copies in `~/.local/bin`,
restoring the failures described in §spec:image-ships-shell-tools.

Rationale: the skel file provides a working default at account creation.
The chezmoi↔userbox bootstrap cycle no longer arises, because chezmoi
installs from `ujust setup-user` (§spec:ujust-setup-user) rather than
from the userbox.

### ujust setup-user recipe §spec:ujust-setup-user

The `ublue-os-just` package owns `/usr/share/ublue-os/justfile` and
imports numbered `.just` files up through `50-akmods.just`. It provides
a single downstream extension point: `import? ".../60-custom.just"`.
`just` has no glob imports, so files placed in the directory but not
imported are invisible to `ujust`.

`60-custom.just` is a shim that chains imports to domain-specific
recipe files. It contains no recipes of its own. The image build
installs it alongside the recipe files it references:

| Source file | Installed as | Content |
| --- | --- | --- |
| `build_files/60-custom.just` | `60-custom.just` | Import shim |
| `build_files/tilefin.just` | `61-tilefin.just` | General recipes (`setup-user`) |
| `build_files/bmd.just` | `62-bmd.just` | Blackmagic DeckLink recipes |

Adding a new recipe domain: create a `.just` file, add an `import?`
line to `60-custom.just`, and a `cp` line to `build.sh`.

`tilefin.just` provides a `setup-user` recipe that provisions a new
user's development environment in one step:

The recipe presents three interactive gum menus (all items selected by
default, user deselects with space):

1. **Native CLI tools** — Claude Code, uv, mise, gh, chezmoi, bws, the
   lint gate (shellcheck), and the Kubernetes clients. Installed to
   `~/.local/bin` via vendor curl installers, upstream release
   binaries, or `mise use -g`. All idempotent.
2. **Flatpak apps** — Zen, Firefox, Bitwarden (selected by default); Slack,
   Discord, Signal, Proton VPN, Trayscale, Ristretto, Ente Photos
   (available, unselected). Installed as
   user Flatpaks (`--user`), which persist in `~/.local/share/flatpak`
   and self-update independently of the image.
3. **Userbox container** — yes/no. Assembles from
   `~/.config/distrobox/userbox.ini`.

When an optional image argument is provided, the recipe rewrites the
`image=` line in the `.ini` before assembly. This supports switching
images or overriding the skel default without chezmoi.

The recipe is idempotent. Running it again updates native tools,
skips already-installed Flatpaks, and reassembles the userbox with
`--replace`.

#### Stale userbox exports §spec:stale-userbox-exports

Before installing anything, the recipe shall remove every distrobox
export wrapper in `~/.local/bin` whose name matches an executable in
`/usr/bin`. It shall leave other files in `~/.local/bin` alone, including
wrappers for tools the image does not ship, such as `fvm`.

*Why*: distrobox removes an export only when told to, never when its
entry leaves `exported_bins`. A machine assembled before the shell tools
returned to the image (§spec:image-ships-shell-tools) kept their
wrappers, and `~/.local/bin` precedes `/usr/bin` on `PATH`
(§spec:user-local-bin-path). The prompt, `ls` and `cat` then ran inside
the container: the prompt reported the container on the host, and
`eza` and `bat` read the container's filesystem. Matching on `/usr/bin`
catches every shadowing wrapper without a list of tool names to keep in
step with the image.

#### Default browser §spec:default-browser

`ujust default-browser [app-id]` shall hand `x-scheme-handler/http`,
`x-scheme-handler/https`, `text/html` and `application/xhtml+xml` to one
installed browser Flatpak through `xdg-mime default`, which writes the
user's `~/.config/mimeapps.list`. `setup-user` shall run it after the
Flatpak installs, outside the app-selection branch.

- With an app ID, the recipe sets that browser, and fails if it is not
  installed.
- Without one, it considers Zen and Firefox, in that order. One installed
  browser becomes the default. With both, a gum menu asks, preselecting
  the current default or else Zen. With neither, it changes nothing.

*Why*: Fedora's `/usr/share/applications/mimeapps.list` sends web links
to Firefox, and `setup-user` installs Zen beside it, so every new account
opened links in Firefox. A browser's own "make default" button can't fix
it, because a Flatpak can't write the host's `mimeapps.list`. niri ships
no settings panel for default applications, so the recipe is also the way
to change the choice later.

### Compose provider §spec:compose-provider

The image installs `docker-compose`.

Rationale: `podman compose` is a shim that execs an external provider. The
image ships podman but shipped no provider, so every compose command failed
with `looking up compose provider failed`. A host capability the image
already claims half of belongs in the image, not in a per-user install.
`docker-compose` over `podman-compose` because podman prefers it and it
implements Compose semantics more faithfully — `stop <service>` stops every
replica, where `podman-compose` stops one.

### Kubernetes clients §spec:k8s-clients

`setup-user` installs `kubectl`, `talosctl`, `helm`, `kubeseal`, `mc` and
`kind` through `mise use -g`, at loose versions.

Rationale: these are leaf binaries. No configuration in this image refers to
them, so they carry none of the coupling that keeps the shell tier in the
image (§spec:image-ships-shell-tools), and baking them in would mean an image
rebuild and a reboot to update a command-line client.

The versions are loose deliberately. `kubectl` is supported within one minor
version of the API server and patch versions do not affect compatibility, so
a single set of clients serves every cluster reached from this host — which
is the point of the skew policy, and the reason a per-repository pin would
solve a problem Kubernetes does not have. `helm` is held at `3.21` only
because a bare `3` resolves to a release candidate.

### Lint gates reachable on PATH §spec:lint-gates-on-path

`setup-user` installs `shellcheck` into `~/.local/bin`.

Rationale: project `ci.sh` scripts and the governance skills guard these
tools with `command -v` so a machine without them still runs. The guard
skips silently, so a local run reports success where the remote gate
would fail. Installing them makes a local check mean what it appears to
mean.

Neither `vale` nor a markdown linter is installed. The governance
contract pins both and resolves them itself — `vale` through `mise`,
which fronts aqua's registry of errata-ai's own release archives, and
the markdown linter through `uvx`. A copy installed here is a second
version to drift from that pin rather than a convenience.

`shellcheck` has no such resolver: the `ci.sh` scripts that call it are
project-owned, name it directly, and pin nothing.

### Systemd user unit for auto-assembly (chezmoi) §spec:userbox-auto-assembly

A systemd user service (`~/.config/systemd/user/userbox.service`) runs
`distrobox assemble create --replace` on login. Managed by chezmoi.

```ini
[Unit]
Description=Assemble userbox distrobox container

[Service]
Type=oneshot
ExecStart=/usr/bin/distrobox assemble create --replace --file %h/.config/distrobox/userbox.ini
RemainAfterExit=true

[Install]
WantedBy=default.target
```

The service starts after login and does not block the GUI session. With
a cached image, container assembly takes ~10 seconds in the background.

## Sunshine streaming server §spec:sunshine

*Status: not started*

The image shall include Sunshine for game/desktop streaming.

Sunshine requires direct GPU access (NVENC encoding), KMS/DRM capture,
udev rules for virtual input devices, and a systemd service. These are
system-level integrations that cannot run from a distrobox.

*Requirements to be specified after research into Sunshine's Fedora
packaging and Niri/Wayland compatibility.*

## VS Code §spec:vscode

*Status: complete*

The image installs VS Code from Microsoft's yum repository. The build
adds the repo and installs the `code` package directly.

Rationale: the previous base (Bluefin-DX) provided VS Code; base-nvidia
does not. VS Code is a host application that attaches to containers — it
does not belong in the userbox.

## Tailscale mesh VPN §spec:tailscale

*Status: complete*

### Problem

Bluefin-DX shipped the `tailscale` RPM and enabled `tailscaled.service`;
`base-nvidia` ships neither. The rebase (§spec:base-image-rebase) dropped
both, along with the Trayscale Flatpak. The Flatpak survives on machines
that predate the rebase — Flatpaks live in `/var`, which image updates
never touch — leaving a GUI with no daemon behind it.

Client-side layering (`rpm-ostree install tailscale`) is not the answer.
`rpm-ostreed-automatic.timer` re-resolves every layered package against
its remote repo on each staged upgrade, so an unreachable
`pkgs.tailscale.com` turns into a failed system update. Baking the
package into the image moves that failure into CI.

### Design

The build adds Tailscale's yum repo and installs `tailscale`, following
the pattern already used for VS Code (§spec:vscode). The repo `baseurl`
is keyed on `$basearch` rather than `$releasever`, so it does not pin the
image to a Fedora release.

`tailscaled` runs on the host, not in a container: it opens
`/dev/net/tun`, creates `tailscale0`, and rewrites routes and DNS in the
host network namespace.

Two steps stay per-machine and are deliberately not in the image:

- `tailscale up` — enrolls the node in a tailnet, which is an account
  action, not an image property.
- `tailscale set --operator=<user>` — chowns
  `/run/tailscale/tailscaled.sock` to a login user. Without it the
  socket is root-only, and Trayscale connects to nothing.

Trayscale is offered by `ujust setup-user` rather than baked in, matching
every other Flatpak (§spec:desktop-apps). No Flatpak override is needed:
upstream's manifest already grants `filesystems=/run/tailscale:ro`. The
override the pre-rebase build wrote is obsolete.

### tailscale in image §spec:tailscale-installed

The image contains `/usr/bin/tailscale`, `/usr/sbin/tailscaled`, and
`/usr/lib/systemd/system/tailscaled.service`.

### tailscaled enabled at build §spec:tailscaled-enabled

`tailscaled.service` shall be enabled in the image, so a node reaches the
login-ready state on first boot without a manual `systemctl enable`.

## Dynamic GPU detection for hybrid Intel+Nvidia systems §spec:gpu-detection

*Status: complete*

Where an Intel iGPU drives the display and the Nvidia GPU is reserved
for CUDA or PCI passthrough (§spec:virtualization), Nvidia rendering
variables (`GBM_BACKEND`, `__GLX_VENDOR_LIBRARY_NAME`,
`LIBVA_DRIVER_NAME`) point niri at a GPU with no outputs. niri then
fails to start or renders incorrectly.

`niri-session.sh` exports those variables only when a DRM connector on
an Nvidia-driven card reports a connected display and the machine
carries no passthrough designation. Otherwise they stay unset and Mesa
selects Intel. A designated passthrough GPU never drives the desktop,
even with a monitor cabled to it (§spec:passthrough-desktop-gpu). `config.kdl` carries only
hardware-independent variables (`XDG_SESSION_TYPE`, `XCURSOR_SIZE`,
`ELECTRON_OZONE_PLATFORM_HINT`).

`WLR_NO_HARDWARE_CURSORS` is gone. It is a wlroots variable, and niri,
built on Smithay, ignores it; niri's equivalent is
`debug { disable-cursor-plane }`.

## Rebase from Bluefin-DX to base-nvidia §spec:base-image-rebase

*Status: complete*

The image once built on Bluefin-DX (`bluefin-dx-nvidia-open:gts`). It
pulled in four layers of upstream packages, then stripped most of them:
GNOME Shell, GDM, Homebrew, and every GNOME extension. Packages the build
never referenced — Docker, Cockpit, ROCm, Incus/LXC, Samba/AD/Kerberos,
backup tools — added size and attack surface for no benefit.

The image now builds on `ghcr.io/ublue-os/base-nvidia`, the lowest
Universal Blue layer that carries the Nvidia drivers. It ships no desktop
environment, display manager, or application packages. §spec:base-image
records the tracked tag. The build installs what Bluefin-DX supplied and
this image still needs: VS Code (§spec:vscode), Tailscale
(§spec:tailscale), and `fish`. `nvidia-container-toolkit` and
`xdg-desktop-portal-gtk` come from the base image.

## Automated releases §spec:releases

*Status: complete*

Flywheel (`point-source/flywheel`) generates semver tags and a CHANGELOG
from conventional commits, driven by `.flywheel.yml`. It replaced
release-please on 2026-08-31.

Two flywheel workflows carry it, both SHA-pinned rather than tracking a
tag: the action receives a GitHub App private key, and a floating tag would
let its repository repoint that credential at new code without review.

- **flywheel-pr.yml** — runs on pull request. Checks the conventional-commit
  title and auto-merges the types `.flywheel.yml` permits.
- **flywheel-push.yml** — runs on push. Cuts a release on the managed
  branch and maintains `CHANGELOG.md` and `version.txt`.

`build.yml` keeps its existing role, adding semver tags to the container
image when a git tag exists on the commit (e.g.
`ghcr.io/.../tilefin-nvidia-open:0.4.0`).

`auto_merge` is deliberately narrow. This image boots a workstation, so
every version-bumping type — `feat`, `fix`, `perf`, and any `!` breaking
variant — gates on a human, and only non-bumping types merge unattended.

Credentials are `vars.FLYWHEEL_GH_APP_ID` and
`secrets.FLYWHEEL_GH_APP_PRIVATE_KEY`, from the Flywheel GitHub App
installed on the account. Dependabot is a separate gate: those PRs
auto-merge under `chore` only once the App private key is also registered
in the Dependabot secret store, and wait for review until then.

### Why release-please was dropped

No defect in release-please. Other projects maintained alongside this one
converged on flywheel and this repository was the outlier.

One artefact of the old setup is worth recording, because it hid in plain
sight for months. `auto-merge-release.yml` existed to merge release PRs once
CI passed, and **never executed a single step**. Its `if:` value carried
`'autorelease: pending'` unquoted, and YAML terminates a plain scalar at a
colon-space regardless of the inner single quotes, so the file never parsed.
GitHub could not read it well enough to know it wanted `pull_request` only,
so every push produced a zero-job failed run — identifiable by the run being
named for the file path rather than the workflow. Release PRs were therefore
never auto-merged, and the red mark on every push was that same failure
repeating. Flywheel takes over the capability, so the file is deleted rather
than repaired.

Daily and push builds continue producing `latest` and date-stamped
tags. Semver tags are additive — they appear only when a release is cut.

Version history: 0.1.0 (Sway on Bluefin-DX), 0.2.0 (Hyprland on
Bluefin-DX), 0.3.0 (Niri on Bluefin-DX), 0.4.0 (Niri on base-nvidia).

## Required status checks §spec:quality-gate

*Status: complete*

### Problem

Two workflows in this repository failed silently for months.
`auto-merge-release.yml` never parsed, so it never ran a step
(§spec:releases). The image build's path filter was missing
`predicate-quantifier`, so its docs-only skip never fired and every
documentation change paid a full image build. Neither was visible in review,
and no check would have caught either.

Nothing validated `build_files/build.sh` — roughly 500 lines of shell that
*is* the image — and nothing validated the workflows themselves.

### Design

Three required status checks, the names the bug-free-happiness ruleset
template fixes for every adopting repository, so one ruleset definition
serves all of them. The names are the contract; what runs behind each
varies by repository.

| Check | Role |
| --- | --- |
| `flywheel/conventional-commit` | commit message hygiene, supplied by flywheel |
| `quality / governance` | SPEC, ROADMAP and README governance |
| `quality / correctness` | the image builds, and its scripts and workflows pass static analysis |

A repository with nothing to put in a class ships the summary job saying
so, rather than dropping the check from the ruleset. Removing it trades a
visible gap for an invisible one, and the entry has to be restored the
moment the repository grows the capability.

### Summary jobs carry the required checks §spec:require-aggregate-check

A required status check shall name a summary job that reports on every run,
and the number of required checks shall follow the template's classes
rather than the number of kinds of work.

Two constraints set the shape.

A skipped job reports nothing at all. The image build skips on
documentation-only pull requests, so requiring it directly would leave the
check pending forever and the pull request unmergeable. Each
`quality / <class>` summary job exists for this: it runs under
`if: always()`, depends on every job in its class, counts a skipped
dependency as a pass, and fails when any dependency failed or was
cancelled. The same trap catches a check name copied between repositories:
a context no workflow emits is indistinguishable, from the ruleset's side,
from one that has not reported yet.

`needs:` cannot cross workflow files, so a summary covers only its own
file. Every job that gates a merge therefore lives in the quality workflow,
behind one of the two summaries. Adding a job means adding it to a
summary's `needs`; the ruleset does not change.

Splitting a further required check out by *kind* of work, static analysis
against tests say, is rejected. Individual job results are visible in the
checks list whatever the ruleset names, so another context adds no
information; it only adds another thing to keep in sync across every
adopting repository. A new class earns its place when the *policy*
differs, such as an advisory suite that should report without blocking,
and it enters the template rather than one repository's ruleset.

### Quality gate contents §spec:quality-gate-contents

`quality / correctness` aggregates the image build and `static-analysis`.
`quality / governance` aggregates the governance lint. Flywheel's own
release commits skip the class work, as Flywheel's classifier identifies
them.

`static-analysis` runs `shellcheck` over `build_files/` and `test/`, and
`actionlint` over `.github/workflows/`, from version-pinned images rather
than the runner's copies so the tool versions do not drift underneath the
gate. It takes seconds and reports independently of the image build.

`actionlint` is the direct answer to the failure that motivated this
section: run against the deleted `auto-merge-release.yml`, it reports
`could not parse as YAML` with the file, line and column. Adopting it also
found a `concurrency` group referencing `inputs` that the build workflow never
declares.

### Quality and publishing run in separate workflows §spec:quality-publish-split

The quality workflow runs on pull requests and in the merge queue, and
builds the image without pushing it. The build workflow runs after merge,
on pushes to main, on release tags, daily and on demand, and builds, pushes
and signs the image. Both call one reusable image workflow, so the image a
pull request proves is the image a release publishes.

**Why separate:** a branch ruleset gates only the quality phase. Publishing
has no pull request to block, and its triggers (tags, schedule, pushes to
main) have no place in a merge gate. Sharing one workflow made every
publishing change a change to the gate, and every gate change a risk to
publishing.

**Why one image workflow:** two copies of the build steps would drift, and
a pull request would then prove an image no release builds. The push and
signing steps run only when the caller asks to publish, and they keep the
ref check in §spec:image-channels as well, so a pull request or merge-queue
build cannot publish even through a mistaken caller.

## Dual-channel image publishing §spec:image-channels

*Status: complete*

### Problem

A machine that tracks `latest` takes every main-branch change and every
upstream base-image rebuild, with no way to stay on a known release or
to roll back to one. The dated snapshot tags did not say which release
they contained, and release tag builds published nothing: the push and
signing steps admitted only the default branch, so `stable` and the
semver tags never reached GHCR.

### Design

Two update channels serve different stability preferences:

| Channel | Tag | Builds on | Contains |
| --- | --- | --- | --- |
| `latest` | `latest`, `latest.v0.4.4.20260318` | Daily cron, push to main | Latest main + whatever upstream shipped that day |
| `stable` | `stable`, `0.4.4` | flywheel tag push (`v*`) | Exactly the code at the release tag, built against current upstream |

`bootc upgrade` pulls the newest image for whichever tag the machine
tracks. `latest` advances daily. `stable` advances only when
flywheel creates a new tag.

#### Tag format

Daily and push-to-main builds embed the current semver from
`version.txt` in the datestamp tag:

- `latest` — rolling, overwritten each build
- `latest.v0.4.4.20260318` — pinned daily snapshot with semver provenance

Tag-triggered builds (flywheel `v*` tags) produce:

- `stable` — rolling release channel, overwritten each release
- `0.4.4` — pinned semver snapshot (rollback target)

The `v` prefix appears in git tags (`v0.4.4`) but not in image tags
(`0.4.4`, `stable`). The daily datestamp tag retains `v` as a
separator: `latest.v0.4.4.20260318`.

#### Push gate

The push-to-GHCR and cosign-signing steps gate on:

```text
github.event_name != 'pull_request' && (
  github.ref == format('refs/heads/{0}', github.event.repository.default_branch) ||
  startsWith(github.ref, 'refs/tags/v')
)
```

This allows both main-branch builds and tag-triggered builds to
publish images.

#### OCI version label

The `org.opencontainers.image.version` label uses the semver from
`version.txt` for all builds (e.g., `0.4.4`), replacing the current
`latest.YYYYMMDD` value. This makes the version visible in `bootc
status` and container inspect output regardless of channel.

### Daily tags include semver provenance §spec:daily-tag-provenance

Daily and push-to-main builds read `version.txt` and produce tags
`latest` and `latest.v<version>.<YYYYMMDD>`. The bare `YYYYMMDD` and
`latest.YYYYMMDD` tags are removed.

### Tag builds publish to stable channel §spec:tag-builds-stable-channel

Builds triggered by `v*` tags produce tags `stable` and `<version>`.
The push gate permits `refs/tags/v*` in addition to the default
branch.

### The publish build runs on every publishing event §spec:build-push-all-events

The build workflow's image job shall run on every event that triggers the
workflow: tag pushes, pushes to main, the schedule and `workflow_dispatch`.
Path filtering lives only in the quality workflow, where it spares
documentation-only pull requests the image build.

Rationale: GitHub Actions skips a job whose `needs` dependencies were
skipped, regardless of the job's own `if` condition. A path filter in the
publishing workflow would have to be skipped on every non-PR event, and
its skip would cascade into the publish. Keeping the filter out of that
workflow removes the cascade rather than working around it.

### OCI version label uses semver §spec:oci-version-label

The `org.opencontainers.image.version` label is set to the value of
`version.txt` for all builds.

A push to the default branch that changes only `version.txt` shall start
a `latest` build, and that build shall cancel any `latest` build still in
progress.

*Why*: Flywheel writes `version.txt` in a release commit after the merge
it releases, and the merge's own build has already read the previous
version by then. Without a build of the release commit, every `latest`
image carried the number of the release before it. The release commit
lands seconds after the merge, so cancelling the merge build keeps one
build per release. Rebuilding `latest` from the release tag was rejected:
tag builds feed only `stable` (§spec:tag-builds-stable-channel).

### Image retention §spec:image-retention

A scheduled cleanup prunes the package on GHCR:

| Images | Kept |
| --- | --- |
| `latest`, `stable`, release versions (`0.12.0`) | Always |
| Daily snapshots (`latest.v0.12.0.20261114`, and the older `latest.20261114` and `20261114`) | 90 days |
| Untagged images | 7 days |
| Signatures whose image no longer exists | Not kept |

*Why*: every build moves `latest` onto a new image and adds a cosign
signature. Unpruned, the package held hundreds of untagged images and
signatures, which buried the tagged images on the package page and made
it hard to see what had been published. Release versions are the
rollback targets `stable` exists for, so they never expire. Ninety days
of snapshots keeps a quarter's daily rollback points on `latest`. A week
of grace for untagged images covers anything pulled by digest.

Expiring a snapshot tag from an image that also carries a channel tag
removes the tag, not the image, so the image `latest` or `stable` points
at is never deleted. Signatures need a tool that follows the cosign
referrer from signature to image: they are tagged (`sha256-….sig`), so
deleting untagged images alone strands them. A manual run defaults to a
dry run.

## Install media §spec:install-media

*Status: complete*

### Problem

The image is consumed via `bootc switch` from a running Fedora system,
which requires an existing installation to migrate from. That migration
carries the previous system's `/etc` forward through a three-way merge,
which is where §spec:cross-release-switch went wrong. There is no path
to a bare-metal install on a new machine.

### Design

bootc-image-builder (BIB) produces installable media from the container
image. BIB offers `anaconda-iso`, `bootc-installer` and `iso` types.
This image builds `anaconda-iso`: it runs the Anaconda installer, so
the operator partitions the disk and creates the account interactively,
which is what provisioning bare metal needs.

**The kickstart is what makes the installer interactive.** Given no
kickstart of its own, BIB generates a complete one and the ISO installs
unattended: `clearpart --all` with no drive restriction, root locked,
no user created, reboot. That erases every attached disk and leaves a
system nobody can log into. It did exactly that on 2026-08-17.

Supplying `[customizations.installer.kickstart] contents` changes the
contract. BIB then adds only the `ostreecontainer` command, so every
other directive is the image's — and every directive omitted becomes a
screen Anaconda stops on. `disk_config/iso.toml` omits partitioning and
account creation so the operator chooses the target disk and sets
credentials. Adding `clearpart`, `autopart`, `part`, `ignoredisk`,
`rootpw` or `user` silently removes an interactive step.

The kickstart also re-points the installed system's origin. Installation
reads the image from the OCI archive on the media, recording
`/run/install/repo/container` as the origin — a path that ceases to
exist once the media is removed, which breaks `bootc upgrade`. A
`%post` runs `bootc switch --mutate-in-place --transport registry`
against the published image. The configs inherited from the upstream
image-template carried that same `%post`, pointing at
`ghcr.io/ublue-os/image-template`; the mechanism was right and only the
target was wrong.

The install runs offline. `ostreecontainer` reads the image from
`/run/install/repo/container` over the `oci` transport, so the media
carries the image and no registry is contacted during installation.

The builder tracks `quay.io/centos-bootc/bootc-image-builder:latest`.
The previous pin, `ghcr.io/lorbuschris/bootc-image-builder:20250608`,
returns 403 and can no longer be pulled.

### Anaconda installer ISO §spec:iso-anaconda

`disk_config/iso.toml` enables the Storage, Runtime, Network, Security,
Services, Users and Timezone Anaconda modules, and disables
Subscription, which is Red Hat entitlement handling. Storage backs the
disk-selection screen and Users the account screen, so the interactive
install depends on both. Builds pass `--rootfs=btrfs`.

Booting the ISO stops at Anaconda without writing to any disk until the
operator selects a destination. The generated kickstart contains no
`clearpart`, `autopart`, `rootpw` or `user`.

The installer does not ask for a hostname. Anaconda keeps that field
inside the Network spoke, and the kickstart's `network` line satisfies
that spoke, so it is never flagged and the field is never seen. An
installed machine therefore has no static hostname: the greeter falls
back to the kernel default and announces it as `fedora`, while the name
it answers to on the network comes from a DHCP lease. `ujust setup-user`
prompts for it (§spec:ujust-setup-user), defaulting to the transient
name, which is the first point after install where a human is present.

`setup-user` also prompts for the login shell. Anaconda creates the
account with `/bin/bash`, while the image ships fish and carries
fish-specific integration (§spec:shell-config), so without a prompt the
shell differs per machine according to which installer made the
account.

### CI builds the ISO §spec:ci-builds-iso-types

The `build-disk.yml` matrix builds `qcow2` and `anaconda-iso`. Builds
run on `workflow_dispatch` and on pull requests touching `disk_config/`
or the workflow itself. Path filters are relative to the repository
root and carry no `./` prefix; the earlier prefixed patterns matched
nothing, so the pull-request trigger never fired.

### Local build recipe §spec:local-build-recipes

`just build-iso` builds the same `anaconda-iso` type from the same
config through `_build-bib`, so a local build exercises the path CI
takes. BIB runs under rootful podman.

BIB no longer pulls the image it is given — it reads it from local
container storage and exits 125 otherwise. `_build-bib` depends on
`_rootful_load_image`, which satisfies this. Invoking BIB by hand needs
`sudo podman pull` first; the CI action pulls both the builder and the
input image itself.

BIB reads that storage from `/var/lib/containers/storage` inside its
container, so the mount has to point at the graphroot podman actually
uses. `/etc/containers/storage.conf` may relocate it — on a host that
does, mounting the default path presents an empty store and BIB reports
`image not known` for an image that is present. `_build-bib` resolves
the path from `podman info` rather than assuming it.

### Verification §spec:iso-verification

An installer that erases disks is verified before it reaches hardware,
not after. Two checks, both cheap:

- Read the generated kickstart out of the build manifest's
  `org.osbuild.kickstart` stage and confirm no `clearpart`, `autopart`,
  `rootpw` or `user`.
- Boot the ISO in a VM against a blank disk and confirm it writes
  nothing while it waits. `just run-vm-iso` exists for this; a plain
  `qemu-system-x86_64` with a raw file and OVMF works equally well.

The unattended build was declared sound on artifact properties alone —
bootable, correct size, image embedded, checksum implanted — none of
which say what it does when it boots.

## Local test VM §spec:vm-test-harness

*Status: complete*

### Problem

`just run-vm-*` handed the built disk to the `qemux/qemu` container as
`/boot.qcow2`. When that container could not parse the image it did not
fail — it downloaded Alpine Linux, created a blank disk and booted that
instead, over a browser console on port 8006. A broken build therefore
presented as a working VM of an unrelated operating system.

Two further faults compounded it. §spec:install-media leaves account
creation to Anaconda, so a disk image built from `disk_config/disk.toml`
had no account and greetd rejected every login. And niri skips software
EGL renderers, so a virtio-gpu without 3D produced a running compositor
that drew nothing.

### Design

`_run-vm` calls `virt-install` against `qemu:///session`. A rootless
session domain reads the image straight from the work tree, so no
relabelling or privileged podman step is needed.

The recipe refuses to start rather than improvising:

- An absent or empty artifact is an error naming the build recipe.
- `qemu-img info` gates disk types; an unreadable image is an error.
- An existing domain is an error pointing at `just clean-vm`.

`--tpm none` is explicit. `virt-install` otherwise attaches an emulated
TPM, and `swtpm` cannot execute under a rootless session. Nothing in the
image needs one — §spec:virtualization carries `swtpm` for Windows
guests.

`--noautoconsole` avoids a hard dependency on `virt-viewer`, which the
image does not ship; the recipe opens the console with `virt-manager`
instead and prints the command when that is absent too.

### Rendering needs 3D §spec:vm-test-harness-gl

The domain requests `virtio,accel3d=on` with `spice,gl.enable=yes`.
Without 3D niri logs `software EGL renderers are skipped` and presents a
blank display, which reads as a hung session rather than a missing
feature. `VM_GL=off` selects plain virtio for hosts without virgl and
warns that the display stays blank. A failed `virt-install` prints the
fallback invocation.

`VM_NAME`, `VM_CONNECT`, `VM_RAM` and `VM_CPUS` override the rest.

## Video capture kernel module §spec:decklink-capture

*Status: complete*

### Problem

The system requires a professional SDI video I/O PCIe card for
broadcast capture and playout. The kernel driver for the capture card
shall load at boot on an immutable bootc/OSTree system where
`/usr/lib/modules` is read-only.

### History: AJA Corvid44

The original capture card was an AJA Corvid44 12G with its open-source
`ajantv2.ko` driver built at image time (multi-stage Containerfile
build with GPU Direct RDMA via `AJA_RDMA=1`). The Corvid44's Xilinx
XDMA engine has a 32-bit DMA mask, which required removing `iommu=pt`
from kernel args so the kernel's direct DMA path could bounce-buffer
through SWIOTLB for addresses above 4 GB. The upstream driver
incorrectly set a 64-bit mask; a fork was maintained to fix this.

The AJA card was removed from the system. The 32-bit DMA constraint,
the forked driver, and the IOMMU workaround are no longer needed.

One finding outlived the card and is recorded here so it is not
rediscovered. The workaround was removing `iommu=pt` rather than fixing the
DMA mask alone because the two mapping paths behave differently on failure:
`dma_direct_map_page` checks `dma_capable()` and falls back to
`swiotlb_map()` when a device cannot reach an address, while
`iommu_dma_map_page` — the path `iommu=pt` selects — has no equivalent
fallback and emits no diagnostic. A restricted-mask device under `pt`
therefore fails silently instead of bouncing. That is a property of the
kernel's `iommu-dma` layer, not of the AJA card, and it applies to any
device with a restricted mask.

### Capture hardware shall use a 64-bit DMA mask §spec:dma-mask-64bit

Capture, network and storage hardware selected for this image shall
advertise a 64-bit DMA mask. A device needing SWIOTLB bounce buffering for
addresses above 4 GB is out of scope.

This closes the constraint rather than carrying it forward. The DeckLink
8K Pro G2 meets it, as does the ConnectX-6 (§spec:st2110). No part of
the image works around a restricted DMA mask, and none shall be added:
the AJA history above is the cost of the alternative — a driver fork, a
kernel-arg workaround, and a silent failure mode with no diagnostic.

### Current: Blackmagic DeckLink 8K Pro G2

The replacement capture card is a Blackmagic DeckLink 8K Pro G2
(quad-SDI, 64-bit DMA). Its kernel driver (`blackmagic-io.ko`,
`snd_blackmagic-io.ko`) ships as source in the proprietary
`desktopvideo` RPM from Blackmagic Design. The RPM requires accepting
a EULA and cannot be redistributed.

Because the driver is proprietary, it cannot be baked into the public
image. Instead, `ujust bmd-install` automates the out-of-band build
and install workflow:

1. User downloads the Desktop Video tarball after accepting the EULA.
2. `ujust bmd-install <path-to-tarball>` extracts the RPM from the
   tarball, builds kernel modules in a disposable Fedora container
   against the running kernel, installs modules/firmware/libraries
   to `/var/lib/blackmagic/`, configures SELinux contexts, installs
   systemd services (`blackmagic-io.service`,
   `DesktopVideoHelper.service`), udev rules, and ld.so config.
3. After kernel updates, the user re-runs the recipe to rebuild.

The recipe lives in `build_files/bmd.just`, installed as
`/usr/share/ublue-os/just/62-bmd.just` and imported via the
`60-custom.just` shim (see §spec:ujust-setup-user). A companion
`bmd-uninstall` recipe removes all installed artifacts.

The DeckLink's 64-bit DMA mask imposes no IOMMU constraints.
`iommu=pt` is safe with this card.

## ST2110 streaming §spec:st2110

*Status: complete*

The ConnectX-6 carries SMPTE ST 2110 media on the kernel's inbox
`mlx5_core` driver. The image adds two things for it: PTP (§spec:ptp)
and IOMMU passthrough for GPU-direct packet I/O (§spec:iommu-mode). It
carries no DOCA, no Rivermax, and no rebuilt `nvidia-peermem`.

### Rejected: Rivermax on DOCA-Host

This section once planned NVIDIA Rivermax for accelerated ST 2110
transport with GPUDirect RDMA. ST 2110 working on the inbox driver
retired the plan. Its costs are recorded so they are not re-derived:

- **DOCA replaces the inbox driver.** Rivermax (v1.81.21) hard-requires
  DOCA-Host, whose kernel drivers supplant inbox `mlx5_core`. DOCA and
  the Rivermax SDK target RHEL and Ubuntu. Fedora is unsupported, and
  whether DOCA's kernel packages build against Fedora's kernel was never
  established.
- **GPUDirect needed a rebuilt module.** Rivermax registers GPU memory
  through `nvidia-peermem` and `ibv_reg_mr()`. ublue's `kmod-nvidia`
  builds `nvidia-peermem` as a stub that returns `-EINVAL` on load,
  because its build environment lacks DOCA-OFED headers. The image would
  have rebuilt and overlaid the module on every kernel bump.

### GPU-direct packet I/O

If a workload needs the NIC to read and write GPU memory directly,
DMA-BUF (`ibv_reg_dmabuf_mr()`) is the path. It shares GPU memory
through the kernel's standard `dma-buf` mechanism, works with upstream
`rdma-core`, and needs no `nvidia-peermem`. Its prerequisites are open
NVIDIA kernel modules on a Turing or newer GPU, kernel 5.12 or later,
and an IOMMU that leaves the NIC's peer-to-peer DMA untranslated
(§spec:iommu-mode). The image meets all three. Rivermax v1.81.21 did not
support DMA-BUF, which is why the rejected plan needed DOCA.

GPU-resident ST 2110 receive and transmit on molecule takes this path: a
raw-packet verbs queue on the ConnectX-6 Dx reads and writes frame
buffers in the RTX 6000 Ada's memory, registered as a DMA-BUF memory
region.

### IOMMU mode §spec:iommu-mode

The image shall set `iommu=pt` alongside `intel_iommu=on`, in
`10-iommu.toml` (§spec:virtualization). Host-owned
devices then DMA through an identity domain. A device bound to
`vfio-pci` for a guest still gets a translated domain, because VFIO
claims the group and attaches a domain of its own, so passthrough is
unaffected.

*Why*: GPU-direct packet I/O fails under a translating IOMMU, and the
failure is functional. With the AMD IOMMU translating, a NIC receive
queue writing into GPU memory registered as a DMA-BUF memory region
faulted on every peer-to-peer write. The kernel logged IO page faults
naming the NIC as requester and GPU BAR addresses as the target, and no
payload landed. With `iommu=pt`, the same path carried eight receive and
eight transmit 2160p59.94 flows on one port with no loss. This is the
peer-to-peer constraint that first put `pt` on the image for GDS
(§spec:gpudirect-storage), and the basis of NVIDIA's `iommu=off`
guidance: a peer reaching the GPU's BAR needs an untranslated path.

The faults fit a NIC domain that holds no mapping for the BAR addresses
the DMA-BUF exporter handed it. Whether the exporter or the importer
should have created that mapping was not established, so a later driver
may make translated mode work. Until a test shows it does, translated
mode counts as broken for this path.

*Cost*: under `pt`, every host-owned device DMAs to physical addresses.
On a machine carrying a capture card and a 100G NIC, and on hosts with
Thunderbolt, that removes the isolation the IOMMU exists to provide. A
faulty device, faulty firmware, or a hostile peripheral can write
anywhere in memory. Two things narrow the exposure without removing it:

- The kernel keeps a device it marks untrusted in a translated domain
  even under `pt`. Firmware marks the ports behind such devices as
  external-facing, which covers Thunderbolt on firmware that sets the
  flag (`iommu_get_default_domain_type()` in `drivers/iommu/iommu.c`).
- §spec:dma-mask-64bit keeps restricted-mask devices off the image, so
  the silent failure `pt` causes for them (§spec:decklink-capture) does
  not arise.

`iommu=pt` selects the default domain type and enables no IOMMU, so each
vendor's driver still has to come up on its own. Fedora's kernel builds
without `CONFIG_INTEL_IOMMU_DEFAULT_ON`, so the Intel driver needs
`intel_iommu=on`. The AMD driver initialises whenever the firmware
describes an IOMMU, and the image sets no `amd_iommu=` argument. That
driver has no `on` option: an earlier image set `amd_iommu=on`, and the
kernel logged `AMD-Vi: Unknown option - 'on'` and ignored it.

#### Alternatives

- **Translated mode for every device** (rejected). It keeps full
  isolation and breaks GPU-direct packet I/O, as above. Lazy
  invalidation (`DMA-FQ`, the Fedora default) changes when unmaps take
  effect and does nothing for a mapping that never existed.
- **`iommu=off`** (rejected). It gives up VFIO passthrough
  (§spec:virtualization) and buys nothing over `pt` for this path.
- **Identity domain for the NIC's group only** (preferred, blocked). See
  §spec:iommu-group-identity.

#### Per-group identity domain §spec:iommu-group-identity

The narrower configuration keeps the IOMMU translating by default and
gives an identity domain only to the IOMMU groups that need peer-to-peer
DMA. The capture card, storage and Thunderbolt keep translation.

The kernel supports this at runtime through
`/sys/kernel/iommu_groups/<group>/type`, which accepts `identity`,
`DMA`, `DMA-FQ` and `auto` (since 5.11). The write succeeds only while
no driver is bound to any device in the group, and fails with `EPERM`
otherwise. The only live change it allows is `DMA` to `DMA-FQ`.

An IOMMU translates a DMA by the requester ID of the device that issues
it. NIC-initiated reads and writes to the GPU's BAR therefore go through
the NIC's domain, and the GPU's own domain governs only DMA the GPU
issues. That reasoning says the NIC's group alone needs `identity`. The
kernel documentation (`sysfs-kernel-iommu_groups`, `p2pdma.rst`) says
nothing either way, so the claim stands unverified until a test shows
it.

The topology suits it. Each ConnectX-6 Dx port is a group of its own,
while the GPU shares a group with its HDMI audio function. Making the
GPU's group `identity`, if that proves necessary, means unbinding both
`nvidia` and `snd_hda_intel`.

*What blocks it*: the drivers bind before anything can write the
`type` file. `mlx5_core` and `nvidia` both load from the initramfs, so a
boot-time switch has to unbind `mlx5_core` from each port, write
`identity`, and rebind, before NetworkManager or PTP (§spec:ptp) touches
the interfaces. For the GPU, unbinding `nvidia` means stopping the
compositor and every CUDA process first. The kernel has no karg that
sets a domain type per device. This stays the preferred option. The image
moves to it once a boot-time unbind proves reliable, and `iommu=pt` leaves
`10-iommu.toml` in the same change.

## PTP time sync §spec:ptp

*Status: complete*

### Problem

ST2110 senders and receivers derive their media clock from a PTP
grandmaster (SMPTE 2059-2). Without `ptp4l` disciplining the NIC's
hardware clock and `phc2sys` carrying that time to the system clock, an
ST2110 stream has no common timebase and receivers cannot align
essences. §spec:st2110 depends on it, as do packet-capture timestamping
and interoperation with third-party ST2110 hardware.

`linuxptp` was reaching machines as an `rpm-ostree` layered package,
which carries the same upgrade fragility described in §spec:tailscale.

### Design

`linuxptp` installs in the `SYSTEM_UTILS` package group, providing
`ptp4l`, `phc2sys`, `pmc`, and `ts2phc`.

Neither `ptp4l.service` nor `phc2sys.service` is enabled. `ptp4l` runs
`-f /etc/ptp4l.conf`, whose shipped default carries a single `[eth0]`
section — an interface no machine here has, and one that differs per
host and per media fabric anyway. Enabling a unit that fails on every
boot is worse than leaving the choice explicit, so configuration stays
a per-machine act in `/etc`.

The packaged defaults suit an ST2110 client once the interface is
corrected: `clientOnly 1` and `time_stamping hardware`, disciplining the
NIC PHC from an external grandmaster rather than electing one.

### linuxptp in image §spec:linuxptp-installed

The image contains `/usr/sbin/ptp4l` and `/usr/sbin/phc2sys`, with
`ptp4l.service` and `phc2sys.service` present but disabled.

## Media CPU partition §spec:media-cpu-partition

*Status: in progress*

### Problem

A paced ST 2110 sender busy-polls one core and releases each packet at a
scheduled time. An interrupt on that core delays every packet behind it.
Interrupts follow the default affinity, which covers every CPU, so any
device's interrupt can land on the sender's core.

On molecule, the GPU's interrupt landed on the core a paced sender polled
on, and frames left 58–241 µs late. On a core with no busy interrupt, the
same sender met the ST 2110-21 narrow sender model (2110TPN) in 4 of 8
runs, against 1 of 8 on the shared core. Fixing it by hand meant writing
affinity masks by IRQ number. IRQ numbers fall out of probe order, so the
fix did not survive a reboot or a kernel update.

### Design

The image carries the mechanism, and the machine carries the choice. No
core number or IRQ number appears in the image. Each machine holds a
partition of its CPUs into a housekeeping set and an isolated set, stored
as local kernel arguments. Pacing-critical threads pin themselves to the
isolated set; the image pins no process.

The partition takes four kernel arguments, each documented in the
kernel's `admin-guide/kernel-parameters` and `admin-guide/cpu-isolation`:

| Argument | Effect on the isolated set |
| --- | --- |
| `irqaffinity=<housekeeping>` | Default affinity of every IRQ allocated after boot excludes it |
| `isolcpus=managed_irq,domain,<isolated>` | Managed IRQs avoid it where their mask allows; the scheduler leaves it out of load balancing, and unbound workqueues stay off it |
| `nohz_full=<isolated>` | The tick stops while one task runs |
| `rcu_nocbs=<isolated>` | RCU callbacks run on housekeeping CPUs |

`nohz_full` already implies `rcu_nocbs` for the same CPUs. The partition
writes both so the command line names each mechanism it relies on.
Fedora's kernel builds with `CONFIG_CPU_ISOLATION`, `CONFIG_NO_HZ_FULL`
and `CONFIG_RCU_NOCB_CPU`, which these arguments need (checked on
7.1.12-200.fc44).

*Why kernel arguments*: `nohz_full` and the `managed_irq` flag bind only
at boot, so the partition costs a reboot whatever else carries it.
Putting scheduler isolation in the same `isolcpus` argument adds nothing
to that cost.

*Rejected: a cgroup v2 cpuset isolated partition* for scheduler
isolation. `cpu-isolation.rst` recommends it over `isolcpus=domain`
because it can change at runtime. Here the partition changes when the
hardware does, and the reboot for `nohz_full` comes anyway. A cpuset
partition would also need a unit to rebuild it on every boot and an owner
for the cgroup the media threads join.

*Cost*: the isolated cores leave the general pool, so builds and other
parallel work lose them. On the isolated set, `nohz_full` makes every
kernel entry and exit more expensive, and the kernel documentation asks
for one task per isolated CPU and no kernel calls in the hot path.
A paced sender posting to a kernel-bypass send queue meets that; a thread
that makes syscalls per packet does not. `domain` isolation lasts until
the next boot.

#### Partition derivation §spec:media-cores-partition

`ujust media-cores` derives a partition from topology and prints it with
the kernel arguments it implies. It applies them only after the operator
confirms, and it never reboots. Deriving from sysfs keeps core numbers
out of the image and out of the operator's head.

The operator names an anchor device, a network interface or a PCI
address of the NIC or GPU the media threads drive, and a count of
physical cores to isolate. The derivation:

- Starts from the CPUs of the anchor's NUMA node (`numa_node`). A value
  of `-1` means one node, and every CPU qualifies.
- Groups those CPUs by shared L3 cache (`cache/index3/shared_cpu_list`)
  and fills the isolated set with whole L3 groups where the count
  allows, so isolated threads do not share a cache with housekeeping
  load.
- Takes whole physical cores, each with all its SMT siblings
  (`topology/thread_siblings_list`). A paced thread then runs on one
  sibling with the other idle.
- Keeps CPU 0 and its L3 group in the housekeeping set, because
  `nohz_full` forces the boot CPU outside the isolated set. When the
  node has a single L3 group, the derivation keeps only CPU 0's
  physical core in the housekeeping set and takes the isolated cores
  from the rest of the group. Isolated threads then share the L3 with
  housekeeping load, and the printed partition says so.
- Takes isolated cores only from the performance cores on a hybrid CPU.
  On Intel hybrid parts the kernel lists them in
  `/sys/devices/cpu_core/cpus` and the efficiency cores in
  `/sys/devices/cpu_atom/cpus`; neither file exists on other CPUs, and
  the derivation then treats every core alike. An efficiency core
  shares its L2 with three others and runs at a lower clock, so a paced
  thread there misses its schedule under load the partition cannot see.

On molecule every device reports one NUMA node, so L3 grouping is the
only locality signal: eight groups of four cores, eight threads each.
Intel desktop CPUs share one L3 across the package, so there the
single-group rule and, on hybrid parts, the core-type rule decide the
partition.

The arguments apply as local kargs through `rpm-ostree kargs`, replacing
an earlier partition rather than adding a second. Local kargs are machine
state, and §spec:karg-drift treats them as deliberate. `ujust media-cores
--remove` deletes them.

#### Boot-time IRQ steering §spec:media-cores-irq-steering

`irqaffinity=` sets the default mask an IRQ gets when it is allocated.
A driver that sets its own affinity afterwards escapes it, and nothing
reports the escape.

When the command line carries an isolated set, a oneshot unit shipped by
the image shall run once late in boot, after the network and GPU drivers
have probed. It shall write the housekeeping set to every IRQ's
`smp_affinity_list`. Managed IRQs refuse the write, and the `managed_irq`
flag already covers them. The unit shall then read each IRQ's
`effective_affinity_list` and log every IRQ whose effective affinity
still intersects the isolated set, naming its action from
`/proc/interrupts`. It shall fail when a movable IRQ still intersects, so
`systemctl --failed` shows it.

A managed IRQ whose mask holds only isolated CPUs is expected: the kernel
routes it there, and it fires only for I/O that tasks on those CPUs
submit. The unit logs it and does not fail.

Without an isolated set, the unit does nothing.

#### irqbalance stays out §spec:media-cores-no-irqbalance

The image ships neither `irqbalance` nor `tuned`. Either would rewrite
IRQ affinity behind the partition. If one is ever added, it shall be
configured to ban the isolated set, and `ujust check-media-cores` reports
it running as a finding.

#### Partition check §spec:media-cores-check

`ujust check-media-cores` reports, and changes nothing:

- The partition arguments on `/proc/cmdline`, and whether
  `/sys/devices/system/cpu/isolated` and `/sys/devices/system/cpu/nohz_full`
  match them.
- Each IRQ whose `effective_affinity_list` intersects the isolated set,
  with its action and its counts on isolated CPUs from `/proc/interrupts`,
  marked managed or movable.
- Whether `irqbalance` or `tuned` is running.

It exits non-zero when a movable IRQ intersects the isolated set, and
prints that no partition is set when the command line carries none.

A managed IRQ shows only by refusing an affinity write, which a read-only
check cannot make. The steering unit records the IRQs that refused its
write in `/run/tilefin/managed-irqs`, and the check reads that record, so
before the unit has run every IRQ reads as movable.

## Peer-to-peer PCIe mode §spec:p2p-pcie

*Status: in progress*

### Problem

GPU-direct packet I/O (§spec:st2110) has the NIC write received payload
into GPU memory and read send payload out of it. On a workstation whose
GPU and NIC sit under different root ports, eight receive and eight
transmit 2160p60 flows lost about 1.5% of received packets. Two settings,
made by hand with `setpci`, removed the loss:

- ACS P2P Request Redirect and Completion Redirect off on both root
  ports. With them set, the root complex sends every peer-to-peer request
  and completion up through the IOMMU instead of routing it from port to
  port.
- A Max Read Request Size of 4096 bytes on the NIC, which reads send
  payload from GPU memory in larger requests.

A `setpci` write lasts until the next boot, and a reset of the device
can undo it sooner.

### Design

The image carries the mechanism, and the machine carries the choice. No
PCI address appears in the image. `ujust p2p-pcie` writes a machine's
root ports as a local kernel argument and its GPU, NIC and root ports to
`/etc/tilefin/p2p-pcie.conf`. It applies both only after the operator
confirms, it never reboots, and `ujust p2p-pcie --remove` deletes both.

| Setting | Carrier | When it applies |
| --- | --- | --- |
| ACS redirect off on the root ports | `pci=disable_acs_redir=` local karg | At enumeration, every boot |
| NIC Max Read Request Size 4096 | udev rule, template unit, `setpci` | Each add and bind of the NIC |

#### Root port derivation §spec:p2p-pcie-derivation

The operator names the GPU by PCI address and the NIC by network
interface or PCI address. The derivation reads only sysfs:

- An interface resolves to its PCI device through
  `/sys/class/net/<interface>/device`.
- The GPU shall be a display controller (class `0x03`) and the NIC a
  network controller (class `0x02`), so swapped arguments are refused.
- An endpoint's root port is the first device on its resolved path
  (`readlink -f /sys/bus/pci/devices/<address>`) below the host bridge
  directory `pciDDDD:BB`. Behind a switch that is not the parent bridge.
  An endpoint directly on the root bus has no root port, and the
  derivation refuses it.
- Two endpoints under one root port name it once.

The kernel argument is one `pci=` argument holding only
`disable_acs_redir=`, with the ports in domain-qualified form:

```text
pci=disable_acs_redir=0000:00:1c.0\;0000:00:1d.0
```

The format follows `Documentation/admin-guide/kernel-parameters.txt`
and `pci_setup()` in `drivers/pci/pci.c`:

- The value is a list of `<pci_dev>` separated by semicolons. A
  `<pci_dev>` is `[<domain>:]<bus>:<dev>.<func>[/<dev>.<func>]*` or
  `pci:<vendor>:<device>[:<subvendor>:<subdevice>]`. The ID form would
  match every root port of the same model, so the derivation writes
  addresses.
- `pci_setup()` splits each `pci=` value at commas, so a comma cannot
  separate devices. It parses every `pci=` argument on its own, so other
  `pci=` options keep working in arguments of their own.
- The kernel keeps only the last `disable_acs_redir=` it parses. The
  recipe therefore replaces every `pci=disable_acs_redir=` argument on
  the deployment, and refuses one joined to other options until the
  operator splits it.
- `pci_enable_acs()` applies the list as each device is enumerated,
  clearing Request Redirect, Completion Redirect and Egress Control on a
  matching device before IOMMU groups form.

The semicolon is written `\;`. GRUB's BLS loader splices the `options`
line into a `linux` command and runs it as GRUB script (`create_entry()`
in `grub-core/commands/blscfg.c`), where a bare `;` ends the command and
drops the rest of the command line. GRUB removes the backslash, so
`rpm-ostree kargs` shows `\;` and `/proc/cmdline` shows `;`. Red Hat's
`10_linux.in` escapes `;` in BLS options for the same reason. A single
root port needs no separator.

*Why a kernel argument*: the kernel derives IOMMU groups from ACS at
enumeration. A runtime write leaves groups that describe isolation the
ports no longer enforce, and a reset of a root port restores redirect.
*Rejected*: `setpci` from a boot unit, for both reasons.
*Rejected*: `pci=config_acs=`, which takes the same separator and states
seven flags where this needs two.

#### NIC read request size §spec:p2p-pcie-read-request

No kernel argument sets an arbitrary Max Read Request Size:
`pci=pcie_bus_perf` only caps it at the Max Payload Size. The image ships
three pieces, inert on a machine without the configuration:

- `80-tilefin-p2p-pcie.rules` matches a network-class PCI device on
  `add` and `bind` while `/etc/tilefin/p2p-pcie.conf` exists, and
  restarts `tilefin-p2p-pcie@<address>.service`.
- The template unit runs `p2p-pcie.sh apply <address>`, which acts only
  on the configured NIC. It writes `CAP_EXP+8.w=5000:7000` (Device
  Control bits 14:12 = `101b`, 4096 bytes), reads Device Control back,
  and fails when the size reads back as anything else.
- The same run writes the read-back, and each configured root port's
  ACS Control, to `/run/tilefin/p2p-pcie/<address>`. An unprivileged
  process reads only the first 64 bytes of configuration space, and both
  registers lie past them, so this record is how an unprivileged check
  sees them.

The configuration holds one `KEY=value` a line, read with `sed` and never
sourced, because a root unit reads it:

```text
GPU=0000:0a:00.0
NIC=0000:0b:00.0
ROOT_PORTS=0000:00:1c.0 0000:00:1d.0
```

*Why a udev rule*: a driver reload and a hot add each emit `bind` or
`add`, and the rule applies the size again. `bind` follows the driver's
probe, so a driver that sets its own read request size at probe is
overridden. The rule starts a unit rather than running `setpci` itself,
so a failure shows in `systemctl --failed` and the journal names it.
*Rejected*: a boot-time oneshot, which a driver reload undoes until the
next boot.

*Limit*: a recovery that restores saved state, such as AER recovery,
writes back Device Control as the driver last saved it, which can
predate the write, and emits no udev event. The live read in
§spec:p2p-pcie-check shows it.
`systemctl restart tilefin-p2p-pcie@<address>.service` applies the size
again.

#### Exclusion with GPU passthrough §spec:p2p-pcie-exclusion

P2P PCIe mode and GPU passthrough (§spec:gpu-passthrough) shall not both
be set on one machine. With redirect off, the kernel no longer counts
the path through a root port as isolated, and puts each endpoint below
it in the root port's IOMMU group (`pci_device_group()` in
`drivers/iommu/iommu.c`). A VM then cannot take the GPU's group without
the bridge, and §spec:passthrough-setup refuses a group with devices
other than the GPU's own functions.

- `ujust p2p-pcie` shall refuse while the passthrough designation
  `/etc/tilefin/gpu-passthrough.conf` (§spec:passthrough-desktop-gpu)
  exists, and name the files to delete.
- `ujust setup-gpu-passthrough` shall refuse while
  `/etc/tilefin/p2p-pcie.conf` exists or `/proc/cmdline` carries
  `disable_acs_redir`. The command line covers the boot between
  `ujust p2p-pcie --remove` and the reboot that ends it.

#### Mode check §spec:p2p-pcie-check

`ujust check-p2p-pcie` reports, and changes nothing:

- The configured GPU, NIC and root ports, and whether the root ports
  derived from the live topology still match them.
- Whether each root port is in the last `disable_acs_redir=` list on
  `/proc/cmdline`.
- Each endpoint's IOMMU group, whether it shares that group with its
  root port, and whether the GPU and the NIC share one. An endpoint
  directly below its root port and apart from its group means redirect
  is still on. Behind a switch, the switch's downstream port can keep
  ACS of its own, so the group is reported and not judged.
- The record in `/run/tilefin/p2p-pcie`: the NIC's read request size and
  each root port's ACS Control.
- Run as root, the live ACS Control Request and Completion Redirect bits
  (`setpci -s <port> ECAP_ACS+6.w`) and the NIC's read request size
  (`setpci -s <nic> CAP_EXP+8.w`).

It exits non-zero when any of these is off. Without the configuration it
prints that the mode is not set and exits 0, unless the command line
still carries `disable_acs_redir`.

Whether the GPU and the NIC share a group is reported and not checked.
The kernel merges two root ports' groups only when the ports are DMA
aliases or functions of one multifunction slot, so ports in separate
slots keep separate groups with redirect off.

## NVIDIA DRM modesetting §spec:nvidia-drm-modeset

*Status: complete*

### Problem

The rebase from Bluefin-DX to base-nvidia (§spec:base-image-rebase) dropped
`nvidia-drm.modeset=1` from kernel args. Bluefin-DX passed it on the
command line; base-nvidia does not. Without DRM modesetting, NVIDIA
cannot properly manage display power states. Display DPMS power cycling
(especially DSC link retraining on 5K displays) corrupts GPU contexts,
causing:

- Electron apps (VS Code, Bitwarden) crash with SIGILL after display
  wakes from sleep.
- Hyprlock renders a flat magenta/red field instead of a blurred
  screenshot after extended display sleep.

The DSC attribution is a hypothesis carried from the original report
and remains unconfirmed. The one reproduction captured since traced to
a display standby setting instead (§spec:display-deep-sleep).

### Design

`30-nvidia-drm.toml` carried `nvidia-drm.modeset=1` from 2026 until
2026-08-31, when it was removed. Three findings retired it:

- **The driver already defaults it on.** NVIDIA enables modesetting by
  default from the 560 series, and this image ships 610. Setting it
  restates a default.
- **The symptom it was adopted against was a display setting.**
  §spec:display-deep-sleep traced the Electron losses to the LG panel's
  Deep Sleep Mode. No capture ever isolated the karg.
- **It is irrelevant to the passthrough target.** Where an Intel iGPU
  drives the display and the NVIDIA GPU is handed to a guest, the GPU
  binds to `vfio-pci` and the NVIDIA DRM driver never drives an output
  (§spec:gpu-detection, §spec:virtualization).

The base image ships `NVreg_PreserveVideoMemoryAllocations=1` in
`/usr/lib/modprobe.d/nvidia.conf`, so suspend and resume keep their
framebuffer handling without configuration from this image.

### DRM modesetting is left to the driver §spec:drm-modeset-karg

This image shall not set `nvidia-drm.modeset`.

Confirm the driver's own value with
`sudo cat /sys/module/nvidia_drm/parameters/modeset`. The file is
root-readable only, which is why the removal rests on NVIDIA's
documented default rather than on a reading from this host; `Y` is the
expected value on 560 and later.

Restore the karg only against a capture showing modesetting off on
hardware this image targets. The reported failing case is a hybrid
laptop whose NVIDIA GPU drives no output — which is also the case where
modesetting changes nothing.

### Display deep sleep and wake disconnects §spec:display-deep-sleep

Bench captures on molecule, 2026-04-10 to 2026-04-15, connector
`card1-DP-4`, kernel 6.19.10 and 6.19.11-100.fc42, driver 595.58.03,
sampling connector `status` and `dpms` at 2 Hz across idle display-off
and wake. The modeset karg was deployed at the time, and `dmesg`
reports `fbcon: nvidia-drmdrmfb (fb0) is primary device`, which the
driver reaches only under modesetting — so these record behavior with
DRM modesetting active.

An LG 40WP95C at 5120x2160 lost applications on wake:

```text
14:08:20.032 connected On
14:08:47.351 connected Off      idle display-off
14:17:01.170 connected On       wake
14:17:02.181 disconnected Off   link drops
14:17:04.717 connected Off
14:17:05.223 connected On
```

Both Bitwarden scopes ended at 14:17:02.31 and the Chromium scope at
14:17:04.93, inside that disconnect. A check twelve seconds later found
VS Code and Bitwarden gone.

A BenQ PD3200U at 3840x2160 on the same connector did not reproduce it:
86 clean On/Off transitions over 19 hours, no `disconnected` sample and
no application loss. The distinguishing variable is the display, not
the DPMS cycle.

The cause is a display setting, not the GPU. Setting
`[Settings] > [General] > [Deep Sleep Mode]` to `[Off]` on the LG ends
the session loss. With it `[On]`, the panel powers down its electronics
in standby and the host sees a hotplug disconnect rather than a display
in standby; the GPU contexts behind the Electron apps do not survive
the reconnect.

LG documents the setting and its power purpose alone. The owner's
manual for this panel gives it as "When [Deep Sleep Mode] is [On],
power consumption is minimized while the monitor is in standby mode",
states no default, and says nothing about link teardown. The disconnect
behavior is established here by capture and corroborated by third-party
reports of the same setting presenting as an unplug to macOS hosts.

Turning it off is an operator step at display bring-up, not image
configuration: the setting lives in the monitor's own non-volatile
storage and no host-side change reaches it.

### Resolved questions

- **Does the karg resolve anything on its own?** No evidence that it
  does. It was adopted against a symptom that traced to a display
  setting, no capture isolated it, and the driver defaults it on
  regardless. Removed on that basis rather than on a disproof.
- **Capture hygiene.** The 2026-04 baseline records kernel and driver
  version but not `/proc/cmdline`, so its karg state is inferred from
  `dmesg`. A repeat shall record the command line directly.

## Manual system suspend §spec:manual-suspend

*Status: complete*

The nwg-bar power menu carries a Sleep button between Lock and Logout
that runs `systemctl suspend`, and `Mod+Shift+L` does the same. Manual
suspend works at any time, in any mode.

Auto-suspend during the workday stays disabled. An unattended suspend
during a long build or VM run is destructive, so the button is how the
user suspends on demand. §spec:auto-suspend adds time-gated auto-suspend
outside business hours in development mode.

## EGL-Wayland platform plugin §spec:egl-wayland

*Status: not started*

### Problem

NVIDIA's EGL implementation does not natively know how to create Wayland
surfaces. Without the `egl-wayland` package, `eglGetPlatformDisplay(
EGL_PLATFORM_WAYLAND, ...)` falls back to Mesa's EGL, which cannot drive
NVIDIA hardware. GDK/Flutter applications then either software-render or
fail to initialize.

Nothing in the base-nvidia driver stack pulls `egl-wayland` as a
dependency — it shall be installed explicitly.

### Design

The image installs `egl-wayland` in the `WAYLAND_CORE` package group.
This allows NVIDIA's EGL to handle Wayland platform display requests,
enabling:

- GDK/Flutter UI rendering directly on the NVIDIA EGL backend.
- Thermion/Filament sharing Flutter's NVIDIA EGL context and display
  via `EGLImage`, avoiding a cross-driver copy.

### egl-wayland in image §spec:egl-wayland-installed

`egl-wayland` is present in the installed image, providing
`/usr/lib64/libnvidia-egl-wayland.so.1` and the EGL external platform
registration at
`/usr/share/egl/egl_external_platform.d/10_nvidia_wayland.json`.

## Image updates §spec:image-updates

*Status: not started*

### Problem

The image ships its kernel arguments in `/usr/lib/bootc/kargs.d`
(§spec:virtualization, §spec:iommu-mode, §spec:nvidia-params-as-kargs).
Only bootc reads that directory. Both update paths ran through
rpm-ostree instead: the automatic staging timer, and `ujust update`,
whose Universal Blue recipe runs `rpm-ostree update`. rpm-ostree deploys
the new image with the booted deployment's kernel arguments unchanged.

On mr-plywood, three rpm-ostree upgrades on 2026-11-13 crossed the image
that added `iommu=pt` and dropped `amd_iommu=on`. A day later the command
line still carried the old pair, until an operator edited it by hand.
Every kernel argument the image adds, changes or drops is therefore
missing from every machine that updates normally, and nothing reports the
gap.

### Design

Every image update, automatic or manual, shall go through bootc, so each
upgrade applies the difference between the booted and the new image's
`kargs.d` (§spec:karg-drift).

- The image shall stage updates automatically with bootc, at most once a
  day, and never reboot to apply them. The next reboot, whatever its
  cause, boots the staged image, as rpm-ostree's `stage` policy did.
  rpm-ostree's automatic timer shall not be enabled.
- The production-mode flag shall gate the bootc timer exactly as it gated
  rpm-ostree's (§spec:production-flag-gates-staging), and the timer shall
  skip a metered connection as rpm-ostree's did.
- `ujust update` shall stage the image with bootc, then update Flatpaks
  and distrobox containers as before. The image's recipe replaces
  Universal Blue's under that justfile's duplicate-recipe rule, where the
  later import wins.
- When bootc refuses to upgrade, for example because the deployment
  carries rpm-ostree layered packages, the update shall fail with bootc's
  error. Falling back to rpm-ostree would reopen the gap silently, and
  layering is outside the image's model (§spec:image-boundary).

The waybar update check and the production-mode recipe read and unstage
deployments through rpm-ostree (§spec:ujust-production-mode). Both work
unchanged, because bootc and rpm-ostree stage into the same ostree
deployment list.

#### Rejected alternatives

- **Keep rpm-ostree and apply `kargs.d` in a post-upgrade hook** — this
  reimplements bootc's diff, and a reimplementation drifts from bootc's
  rules for arguments already present or added locally.
- **Enable `bootc-fetch-apply-updates.timer` as shipped** — its
  `--apply` reboots as soon as an image lands, which turns every update
  into an unscheduled reboot. Production mode exists to prevent exactly
  that surprise.
- **uupd, Universal Blue's updater** — the base image does not ship it,
  and it brings its own policy for Flatpaks, distrobox and power state
  that duplicates `ujust update`.
- **Report or repair drift with a `ujust` recipe** — the gap is
  transitional. Once updates go through bootc, each later change reaches
  the machine by itself, so a one-time operator step per machine
  (§spec:karg-reconcile) costs less than a recipe kept forever.

### Reconcile kernel arguments once per machine §spec:karg-reconcile

bootc diffs two images, never an image against a machine. A change that
shipped while a machine updated through rpm-ostree sits in both the
booted and the new image's `kargs.d`, so no later diff carries it. After
its first bootc upgrade, the operator of each machine shall compare
`rpm-ostree kargs` against the image's `kargs.d`. They shall append what
is missing and delete what a past image added and the image now drops,
using `rpm-ostree kargs` (§spec:karg-drift). On a machine that missed the
2026-11-13 change, that means appending `iommu=pt` and deleting
`amd_iommu=on`.

## Production mode §spec:production-mode

*Status: complete*

### Problem

`rpm-ostreed-automatic.timer` runs in `stage` mode
(§spec:system-services): it fetches the latest image and stages it as
the next deployment while the system is running. The next reboot —
whatever the reason — applies the staged image. There is no per-machine
way to opt out without disabling the timer entirely.

For live workloads (video capture, broadcast, ST2110 streaming, GPU
passthrough VMs) the user's mental model of a reboot is "the system
comes back the way I left it." Auto-staging inverts that: every reboot
is a potential image transition, with kernel modules, NVIDIA driver, and
capture-card kmod versions changing under the user's feet. The staged
image is unvalidated against the workload — a regression in
`kmod-nvidia` or the DeckLink out-of-tree driver (§spec:decklink-capture)
only surfaces post-reboot, often mid-show.

The destructive action is not the reboot — it is staging an unvetted
image *before* a reboot that the user expects to be non-destructive.
Production mode preserves the user's "current system is the system I
want" intent across reboots.

### Design

A flag file at `/etc/tilefin/production-mode` gates the auto-update
service. `/etc` is the per-machine mutable tree on bootc/OSTree —
files written there persist across image upgrades, rollbacks, and
channel switches. Presence of the file means "production mode is on."

A systemd drop-in adds `ConditionPathExists=!/etc/tilefin/production-mode`
to `rpm-ostreed-automatic.service`. The timer keeps firing on schedule;
each invocation checks the condition and silently no-ops while the flag
exists. Re-enabling auto-updates is a single `rm` away — no `systemctl
enable` dance, no risk of image rebuilds re-enabling masked units.

The lock blocks **automatic** staging only. Manual `bootc upgrade`,
`rpm-ostree update`, and `ujust update` go through `rpm-ostreed.service`
(the DBus daemon), not `rpm-ostreed-automatic.service`, and remain
available. A user in production mode who explicitly wants the latest
image can still apply it — the lock prevents surprise, not control.

A `ujust production-mode` recipe owns the lifecycle. `--start` is
interactive when a deployment is already staged: it surfaces the
staged version and asks whether to keep it (next reboot still applies
it; production mode only blocks future staging) or unstage it (reboot
returns to the currently booted image). `--start-from-current` is the
non-interactive form that always unstages, guaranteeing the next
reboot lands on the currently booted image. `--stop` removes the flag;
the next timer firing resumes staging.

Waybar surfaces the mode explicitly in the update-check tooltip and
text (e.g., `production · 5d` vs `development · 5d`) so the user
sees current state at a glance, not just by inspecting `systemctl
status`.

#### Rejected alternatives

- **`systemctl mask rpm-ostreed-automatic.timer`** — works, but the
  mask state lives in `/etc/systemd/system/` as a symlink to
  `/dev/null`. It is not a grep-able policy flag, does not extend
  cleanly to a second timer (e.g., if the base image later enables
  `bootc-fetch-apply-updates.timer`), and is harder to inspect than
  a bare flag file.
- **Disable the timer entirely** — loses the "ready to resume" path.
  Re-enabling is friction; toggling a flag is not.
- **`ExecStartPre` wrapper script that exits non-zero on the flag** —
  same effective behavior as `ConditionPathExists` with more moving
  parts and journal noise. The condition idiom is exactly what
  systemd provides for this.
- **Lock in `/var/` instead of `/etc/`** — `/var` is conventionally
  machine state (caches, spools, logs); `/etc` is policy. A flag
  toggling system update policy belongs with policy.

### Flag file gates auto-staging §spec:production-flag-gates-staging

When `/etc/tilefin/production-mode` exists, `rpm-ostreed-automatic.service`
does not run when triggered by its timer. `systemctl status
rpm-ostreed-automatic.service` reports the unmet condition. When the
flag is removed, the next timer firing stages updates as before.

### Manual updates remain available §spec:manual-updates-available

When production mode is on, `bootc upgrade`, `rpm-ostree update`, and
`ujust update` apply updates as normal. The lock applies only to
timer-triggered automatic staging.

### ujust production-mode recipe §spec:ujust-production-mode

`ujust production-mode --start | --stop | --start-from-current`
toggles the flag. `--start` is interactive: when a deployment is
staged at the time production mode is enabled, the user is prompted
to keep or unstage it. `--start-from-current` always unstages any
staged deployment non-interactively, guaranteeing the next reboot
boots the currently running image. `--stop` removes the flag.

### Waybar surfaces production mode §spec:waybar-production-indicator

When production mode is on, the waybar update module text reads
`production · <age>` and the tooltip includes a `Mode: production` line.
When off, the text reads `development · <age>` — or
`hot-development · <age>` under §spec:hot-development — and the tooltip
shows the same mode name. Staging information continues to display as in
§spec:system-services — production mode does not hide a manually-staged
deployment.

The module re-execs immediately when the flag is toggled. The
`custom/update-check` module declares `"signal": 8`; the ujust
recipe sends `SIGRTMIN+8` to waybar after touching or removing the
flag, so the bar reflects the new mode without waiting for the
hourly poll. A reboot is not required.

### No idle interruptions in production mode §spec:production-no-idle-interrupt

When `/etc/tilefin/production-mode` exists, the hypridle display-off
listener (300s) and the lock listener (600s) are both skipped. The dim
listener (240s) continues to fire as in §spec:display-manager. The
§spec:auto-suspend auto-suspend listener is also skipped — production
machines never auto-suspend.

The gate lives inline in each gated listener's `on-timeout`:
`sh -c '[ ! -e /etc/tilefin/production-mode ] && <action>'`. Hypridle
keeps a single config and is not reloaded on toggle; the flag is
checked at fire time, so the new mode takes effect on the next idle
window.

#### Why gate idle display-off and idle lock

Production environments alternate between long idle stretches and
short urgent bursts of operator activity. A 5-minute display-off or
10-minute auto-lock in the middle of an idle stretch puts the
operator behind a black screen or an unlock prompt at the moment
the workload demands quick interaction.

- **Display-off** hides operator-facing state (status, errors, fader
  positions, capture telemetry). Returning to a dark screen forces a
  wake step before any diagnostic is even visible.
- **Lock** adds an authentication step in the same spot. The mental
  model in production is "the screen I left up is the screen I come
  back to" — idle auto-lock breaks it.
- **Dim** is `brightnessctl`-based and no-ops on desktop hardware
  (no `backlight` class device). On laptops it is harmless background
  behavior. Not gated.

Production mode trades automatic-lock security for predictable
operator latency. The assumption is that production-mode machines
are physically attended (live broadcast, capture booth, control
surface) where the room itself enforces access. `Mod+L` still locks
manually; only the idle trigger is gated.

## Time-gated auto-suspend in development mode §spec:auto-suspend

*Status: complete*

### Problem

A development workstation left idle overnight or over a weekend stays
fully powered — GPU, fans, and PSU drawing wall power with no operator
present. §spec:manual-suspend deliberately disabled auto-suspend because
an unattended suspend during a long build or VM run is destructive. The
result is the opposite failure: a machine nobody is using never sleeps.

§spec:production-mode production mode already separates
attended-production machines (live capture, broadcast) from development
machines. Production machines shall never sleep. Development machines
should sleep when no one is working — but not during the workday, when
an auto-suspend mid-task is the destructive interruption
§spec:manual-suspend guards against.

### Design

In development mode (the `/etc/tilefin/production-mode` flag is absent),
the system auto-suspends to deep §spec:niri-compositor after 30 minutes
idle, but only outside business hours. Business hours are Monday–Friday
08:00–18:00 local time; 18:00:00 itself is outside the window. Manual
suspend (nwg-bar Sleep, `Mod+Shift+L`) works at any time, in any mode
(§spec:manual-suspend). Production mode never auto-suspends, and neither
does §spec:hot-development, the opt-out for a development machine left
running deliberately.

deep §spec:niri-compositor is the target because it is the deepest sleep
state this hardware can wake from via USB (`/sys/power/mem_sleep`
defaults to `deep`); a USB keyboard, mouse, or wireless receiver wakes
the machine. Hibernate (§spec:wayland-stack) is rejected: it is not
USB-wakeable (power-button only) and is not configured — swap is
zram-only, which cannot back a hibernation image.

Idle detection is hypridle's; the suspend decision is a guard script.
hypridle fires each listener once per idle period, so a machine that
went idle during business hours would not auto-suspend when 18:00
passes — the listener already fired and does not re-fire without
intervening activity. A re-arm timer restarts hypridle at 18:00 on
weekdays. The restart begins a fresh idle countdown: an already-idle
machine fires the 30-minute listener again and suspends near 18:30.
Restarting an in-use machine's hypridle is a no-op — it re-subscribes
to idle notifications and nothing fires until the next idle period.
This holds regardless of `ext-idle-notify-v1` fire semantics, because
the timeout is measured from notification-object creation.

### Why a guard script, not an inline gate

§spec:production-no-idle-interrupt gates idle display-off and lock with
an inline `[ ! -e /etc/tilefin/production-mode ] && <action>`. The
auto-suspend gate adds day-of-week and hour-of-day conditions that
exceed what a readable hypridle one-liner can carry and that warrant
tests. The guard is a script alongside the existing waybar helper
scripts, with its clock and flag path overridable so the decision matrix
is testable without suspending the host.

### Why restart hypridle, not a standalone idle check

The re-arm timer could instead query session idle time directly
(`loginctl` idle hints) and suspend without hypridle. Rejected: it would
duplicate idle tracking hypridle already owns and re-derive the same
30-minute threshold. Restarting hypridle reuses one idle source and
keeps the threshold defined in one place.

### Auto-suspend guard §spec:auto-suspend-guard

A guard script suspends the system via `systemctl suspend` unless one of
these conditions holds:

- `/etc/tilefin/production-mode` exists,
- `/etc/tilefin/hot-development` exists (§spec:hot-development), or
- the local time is Monday–Friday and the hour is in [08:00, 18:00).

Weekday derives from `date +%u` (1–5 = Mon–Fri) and hour from
`date +%H`. The flag paths, suspend command, and current time are
overridable via environment variables for testing.

### Idle suspend listener §spec:idle-suspend-listener

hypridle includes a listener that, after 1800 seconds idle, runs the
guard. This replaces the previously commented-out auto-suspend block.

### hypridle runs as a user service §spec:hypridle-user-service

hypridle runs as a systemd `--user` service so the re-arm mechanism can
restart it. The unit is `WantedBy=graphical-session.target` and enabled
image-wide with `systemctl --global enable`, so the target starts it
(§spec:session-targets). `PartOf=` ties teardown to the same target.

The service inherits `WAYLAND_DISPLAY` and `NIRI_SOCKET` from the user
manager, which `niri-session` populates before starting `niri.service`.

### Weekday re-arm §spec:weekday-rearm

A systemd `--user` timer fires at 18:00 Monday–Friday, re-arming idle
detection at the business-hours boundary. It is enabled image-wide via
`systemctl --global enable` (the user manager reaches `timers.target`
independent of the graphical session). The timer triggers a service that
`try-restart`s hypridle — a no-op when hypridle is not running, so an
absent or already-suspended session is unaffected.

## Hot-development mode §spec:hot-development

*Status: complete*

### Problem

§spec:auto-suspend suspends an idle development machine outside business
hours. That is right for a workstation nobody is using and wrong for one
left running deliberately — an overnight build, a long-running VM, a
capture soak test. The operator walks away expecting the work to
continue; the machine sleeps 30 minutes later and the work stops.

§spec:production-mode is the wrong instrument for the exemption. It
holds auto-suspend, but it also holds idle display-off and idle lock and
blocks automatic image staging — the whole attended-operator policy —
when the machine needs only to stay awake. A workstation grinding
through background work overnight is unattended: the display should
sleep and the session should lock.

### Design

A second flag file, `/etc/tilefin/hot-development`, marks a development
machine that shall not auto-suspend. Everything else stays development
behaviour: dim at 240s, display-off at 300s, lock at 600s, and
`rpm-ostreed-automatic.timer` keeps staging images —
§spec:production-flag-gates-staging gates on the production flag alone.

Three modes result, ordered by how much idle behaviour each holds:

| Mode | Dim | Display off | Lock | Auto-suspend | Auto-staging |
| --- | --- | --- | --- | --- | --- |
| `development` | yes | yes | yes | outside business hours | yes |
| `hot-development` | yes | yes | yes | never | yes |
| `production` | yes | no | no | never | no |

The gate lives in the §spec:auto-suspend-guard script, beside the
production and business-hours conditions it joins, and is covered by the
same decision-matrix test. Production takes precedence when both flags
exist: it is the stricter idle policy, and its update lock has no
hot-development counterpart.

#### Rejected alternatives

- **A value inside `/etc/tilefin/production-mode`** — the systemd
  drop-in gates on `ConditionPathExists`, which reads presence, not
  content. Splitting the meaning across a file's existence and its
  contents makes the update lock depend on parsing.
- **A display-off variant of `ujust production-mode`** — conflates two
  policies. This machine is unattended; production mode assumes an
  operator in the room (§spec:production-no-idle-interrupt).
- **`systemd-inhibit` wrapping each long job** — correct where the job
  is known and wrapped, but it requires every background task to opt in.
  The mode is a property of how the machine is used this week, not of
  one command.
- **A longer idle timeout** — trades one wrong constant for another and
  still suspends mid-build.

### Flag holds auto-suspend §spec:hot-development-holds-suspend

When `/etc/tilefin/hot-development` exists, the auto-suspend guard holds
at every hour on every day. Idle dim, display-off, and lock fire as in
§spec:display-manager. Manual suspend stays available
(§spec:manual-suspend).

### ujust hot-development recipe §spec:ujust-hot-development

`ujust hot-development --start | --stop` creates or removes the flag and
signals waybar as in §spec:waybar-production-indicator. `--start`
reports that production mode takes precedence when the production flag
exists.

### Waybar surfaces hot-development §spec:waybar-hot-development-indicator

When the hot-development flag exists and the production flag does not,
the waybar update module text reads `hot-development · <age>` and the
tooltip includes a `Mode: hot-development` line. When both flags exist,
the module reads `production` (§spec:waybar-production-indicator).

## Encrypted credential storage (Secret Service) §spec:credential-storage

*Status: complete*

### Problem

The image ships no freedesktop Secret Service provider. `gh` — and any
application using `org.freedesktop.secrets` — therefore has no encrypted
credential store and falls back to writing its token in plaintext to
`~/.config/gh/hosts.yml` (the fallback is documented in gh's own
`auth login` help: "stored securely in the system credential store. If
a credential store is not found … fallback to writing the token to a
plain text file"). `secret-tool` is present but non-functional because
nothing owns the bus name.

### Design

The image installs gnome-keyring as the Secret Service provider,
auto-unlocked at greetd login.

The greetd PAM stack already ships the keyring hooks —
`-auth optional pam_gnome_keyring.so` and
`-session optional pam_gnome_keyring.so auto_start` — inert while the
module is absent (the `-` prefix ignores a missing module). Installing
`gnome-keyring-pam` activates them with no PAM edits: the login password
unlocks the login keyring at session start. gnome-keyring then owns
`org.freedesktop.secrets`, so gh's secure storage and `secret-tool`
resolve to the encrypted keyring instead of the plaintext fallback.

gnome-keyring shall not take over `SSH_AUTH_SOCK`: the Bitwarden flatpak
ssh-agent owns SSH for this user (§spec:niri-compositor session
wrapper). gnome-keyring 48 no longer ships an ssh-agent component (split
into `gcr-ssh-agent`, which is not installed), and `niri-session.sh`
sets `SSH_AUTH_SOCK` to the Bitwarden socket regardless — so the secrets
keyring and the SSH agent do not collide.

Why local, not a synced vault: no synced vault (Bitwarden, Proton Pass)
implements the Secret Service API — that role is local-only. A gh token
is machine-scoped and revocable, so a per-machine encrypted keyring is
the appropriate store.

Retrieving user-scoped secrets from a synced vault on demand (e.g. a
per-repo `GH_TOKEN` pulled from Bitwarden) is a separate concern handled
by `rbw`, delivered via userbox — not the image. Per the §spec:userbox
boundary, a Bitwarden CLI is a user tool, and it sits alongside `gh`
(also userbox). This image contributes only the existing plumbing: the
direnv hook (§spec:tool-aliases) and `~/.local/bin` on `PATH`
(§spec:user-local-bin-path), which a project's (gitignored) `.envrc`
uses to call `rbw` and export `GH_TOKEN`.

### Secret Service provider §spec:secret-service-provider

`gnome-keyring` and `gnome-keyring-pam` are installed. The daemon
provides `org.freedesktop.secrets`; the greetd PAM stack unlocks the
login keyring with the login password at session start. gh secure
storage and `secret-tool` resolve to this keyring; gh no longer writes
its token to plaintext `hosts.yml`.

## GPUDirect Storage §spec:gpudirect-storage

*Status: not started*

### Problem

A consuming project on this host needs NVIDIA GPUDirect Storage — the
`cuFile` API reading NVMe data directly into GPU memory, with no bounce
buffer through host RAM. GDS does not work on the image as shipped:
`cuFileDriverOpen` fails with `DRIVER_NOT_INITIALIZED (5001)`.

The image carries five NVIDIA modules from ublue's `kmod-nvidia`:
`nvidia`, `nvidia-drm`, `nvidia-modeset`, `nvidia-uvm`, and
`nvidia-peermem`. The last is GPUDirect RDMA for the network path, not
storage, and ships as a non-functional stub (§spec:st2110). There is no
`nvidia-fs`.

### Backed out

This configuration shipped and was verified on 2026-08-03, and was removed
on 2026-08-31. §spec:static-bar1-p2pdma is retained below as the record of
what it did and why, not as a description of the running image. Three
findings drove the reversal:

- **It had already stopped working.** On driver 610.57.04 the pool reads
  empty — `p2pmem/size`, `p2pmem/available` and `p2pmem/published` are all
  `0` — where 610.43.03 gave a populated pool and `gdsio` reporting
  `XferType: GPUD`. The acceptance test did not catch that, because it
  tested for the `p2pmem/` directory, and the directory exists with an
  empty pool.
- **Nothing consumes it yet.** The consuming project reads through an
  abstraction that presents one API over cuFile and POSIX and falls back
  where GDS is absent, so a dev host without it works unchanged. Its own
  benchmark records direct and bounced reads completing in the same time on
  this host, because NVMe latency swamps both — the win here is host CPU and
  RAM, not latency.

  This bullet previously claimed the consumer needed only a distributed
  filesystem, which `p2pdma` cannot serve. That was half right. The
  consumer's eventual target is distributed (§road:gpudirect-storage, which
  needs `nvidia-fs.ko`), but it also has a *local* NVMe read path that
  `p2pdma` serves exactly. Restoring this section is the first step when
  that work starts.
- **It is not free.** `RmForceDisableIomapWC=1` maps BAR1 uncached, which
  slows every CPU-side write through the aperture, and `RMForceStaticBar1`
  pins the whole 48 GiB framebuffer into the aperture across suspend and
  resume — standing cost and standing surface for a path nothing currently
  uses.

The image now leaves BAR1 at the driver's own defaults: resizable, sized to
full VRAM by firmware, write-combined, and mapped through a sliding window.
`NVreg_EnableResizableBar=1` is kept, being idiomatic, free, and
independent of static BAR1.

Restoring the feature means re-adding one `modprobe.d` file and the
initramfs regeneration that carries it (§spec:nvidia-params-as-kargs).
Reopen this section with §road:gpudirect-storage, and repair the acceptance
test before trusting either.

### Design

libcufile has three modes. `compat` bounces through host memory and
defeats the purpose; the other two are real DMA paths:

| Mode | Kernel module | Storage |
| --- | --- | --- |
| `nvfs` | `nvidia-fs.ko` | all VFS filesystems, distributed FS, NFS over RDMA |
| `p2pdma` | none | ext4/XFS on NVMe; no RAID0 or multipath |

The split is by storage type, not by preference: `p2pdma` covers NVMe
block devices and nothing else, so any distributed filesystem is
`nvfs`-only and out of reach here (see Deferred, below).

This image uses `p2pdma`. As of CUDA 12.8 it drives GDS through the
upstream NVMe driver and the kernel's PCI P2PDMA layer; NVIDIA states it
"eliminate[s] the need for custom MOFED NVMe patches and nvidia-fs.ko to
support GDS with Ext4 and XFS with NVMe drives."

Every prerequisite is already met — kernel 7.1.5 (≥ 6.2),
`CONFIG_PCI_P2PDMA=y`, open driver 610.43.03 (≥ 570), CUDA 13.2
userspace, plain NVMe with no RAID0 or multipath. Only a driver registry
key is missing (§spec:static-bar1-p2pdma). Kernel and driver versions
track the base image and move with it; the constraints are the floors,
not these exact builds.

Scope is the host enabling config alone. GDS userspace — `libcufile`,
`gdscheck` — is a CUDA toolkit component belonging to the consuming
project (see §spec:out-of-scope), matching the split this image draws
everywhere between host enabling config and userspace tooling.

That split leaves one obligation on the consumer: libcufile ships
`"use_pci_p2pdma": false`, so p2pdma is off by default and shall be
enabled in `cufile.json` (system-wide at `/etc/cufile.json`, or per
process via `CUFILE_ENV_PATH_JSON`). Neither the image nor the CUDA
packages create that file. A consumer that skips this gets `compat`
— a working cuFile API backed by a CPU bounce buffer — with no error to
distinguish it from a hardware or driver limitation.

#### PCIe topology

The GPU and the NVMe drives sit on different root complexes: the GPU at
`0000:41:00.0` under host bridge `0000:40`, both NVMe controllers under
`0000:20` (`0000:21:00.0` boot, `0000:22:00.0` the XFS data volume).
They share no upstream bridge, so the kernel classifies the transfer as
`PCI_P2PDMA_MAP_THRU_HOST_BRIDGE`.

That is supported here rather than rejected. `calc_map_type_and_dist()`
in `drivers/pci/p2pdma.c` disqualifies such a pair only when
`!cpu_supports_p2pdma() && !host_bridge_whitelist(...)`, and
`cpu_supports_p2pdma()` returns true for "any AMD CPU whose family ID is
Zen or newer" — this machine is a Threadripper PRO 3975WX, family 0x17.
The Intel-only device whitelist is never consulted. PCIe ACS redirect
likewise does not disqualify the path: it only downgrades the
shared-bridge `PCI_P2PDMA_MAP_BUS_ADDR` fast path, which a
cross-root-complex pair never takes.

Traffic therefore crosses the root complex by design, which bounds
achievable bandwidth below what a shared-switch topology would give.
That is a performance ceiling, not a functional blocker.

### Deferred: building nvidia-fs.ko

Compiling nvidia-fs into the image was prototyped and deferred, not
ruled out — see "Network filesystems require it" below. It is
buildable — the module needs one driver header (`nv-p2p.h`, public
because the image runs the *open* driver), symbol CRCs read from the
shipped `nvidia.ko`, and `kernel-devel` from Fedora's `updates-archive`
— but:

- The `nvfs` path wants NVMe driver patches from DOCA's
  `mlnx-nvme-dkms`. DOCA does not target Fedora (§spec:st2110), so the
  module alone may not deliver a working DMA path.
- It commits the image to rebuilding an out-of-tree module against every
  kernel bump, pinned to an nvidia-fs release that supports that kernel.
- The result is unsigned. ublue signs its akmods with a key this repo
  does not hold, so the module loads only with Secure Boot disabled.

`p2pdma` avoids all three, and covers the local-NVMe workload this
section was raised for.

#### Network filesystems require it

`p2pdma` is restricted to NVMe block devices. NVIDIA scopes the
exemption explicitly: nvidia-fs.ko "is not necessary for the case of
mounts of NVMe (local or with NVIDIA DOCA SNAP) for cuFile in CUDA
version 12.8 and higher" — NVMe only, nothing else.

GDS against a distributed filesystem — Lustre, WekaFS, EXAScaler, GPFS,
or NFS over RDMA — therefore still needs the `nvfs` path and
`nvidia-fs.ko`. Nothing in §spec:gpudirect-storage delivers that, and no
configuration of what §spec:gpudirect-storage does deliver reaches it.
When such a workload arrives this section reopens with the three costs
above intact, plus probably a fourth: RDMA-backed distributed clients
are likely to want the DOCA/MOFED stack, which does not target Fedora
(§spec:st2110). That dependency is inferred rather than verified, and
should be checked before it is planned around.

### Static BAR1 for PCI P2PDMA §spec:static-bar1-p2pdma

**Not applied.** This subsection records a configuration the image shipped
between 2026-08-03 and 2026-08-31 and no longer carries (see Backed out).
It is kept because the reasoning is expensive to rediscover, and reinstating
it is the first step whenever §road:gpudirect-storage resumes.

The kernel's P2PDMA allocator hands NVMe the GPU's BAR1 addresses
directly, which requires the framebuffer to be statically mapped into
BAR1 rather than mapped through a sliding window. That took
`NVreg_RegistryDwords=RMForceStaticBar1=2`, delivered through
`/usr/lib/modprobe.d/nvidia-tilefin.conf` rather than a kernel arg
(§spec:nvidia-params-as-kargs explains why).

The value is `2` (AUTO), not `1` (ENABLE). Per `nvrm_registry.h`, AUTO
maps static BAR1 only when BAR1 is big enough to map all of FB once plus
an allowance for other expected BAR1 mappings, whereas ENABLE "does not
take into account other
expected BAR1 mappings and may lead to BAR1 exhaustion later". Those
other mappings are GPUDirect RDMA's, which the static-BAR1 configuration
had to leave room for.

Static BAR1 does not conflict with resizable BAR; it requires a BAR1
large enough to map the whole framebuffer. What supplies that size is
the firmware, not the driver: on the target hardware BAR1 is 65536 MiB
against 49140 MiB of framebuffer — leaving ~16 GiB for other mappings —
while `NVreg_EnableResizableBar` read back as `0`, because the option
was set in `modprobe.d` and never applied
(§spec:nvidia-params-as-kargs). UEFI "Above 4G Decoding" and "Resizable
BAR" are therefore the real prerequisites. The driver-side opt-in is set
as a karg alongside the dword to make the request explicit rather than
incidental.

`RmForceDisableIomapWC=1` is set alongside it, and is not optional
despite NVIDIA documenting it as a workaround "for chipsets where
write-combine is broken". The driver gates P2PDMA registration on both
conditions — `uvm_devmem.c` returns early on
`!static_bar1_size || static_bar1_write_combined` before it ever calls
`pci_p2pdma_add_resource()` — so a write-combined static BAR1 registers
no `p2pmem` pool and cuFile silently falls back to `compat`. The cost is
that BAR1 is mapped uncached rather than write-combined, slowing
CPU-side writes through the aperture; GPU and NVMe DMA are unaffected.

The two keys go in one `NVreg_RegistryDwords` value separated by `;`,
which rules out delivering it as a kernel arg. GRUB parses `;` as a
statement separator and truncates the kernel line there, and quoting
does not rescue it because bootc normalises the quotes away when writing
the BLS entry — observed twice, with the entry holding both pairs while
`/proc/cmdline` and `/proc/driver/nvidia/params` showed only
`RMForceStaticBar1=2`. The driver hardcodes the separator
(`rm_string_token(&ptr, ';')` in `osapi.c`), so there is no alternative
to fall back on.

This one parameter therefore ships in
`/usr/lib/modprobe.d/nvidia-tilefin.conf`, which puts no bootloader in
the path, and the image regenerates its initramfs so the file is
actually read (§spec:nvidia-params-as-kargs). The `;`-free parameters
stay as kargs, so a dracut failure cannot regress settings that already
work.

The observable signal that both gates passed is
`/sys/bus/pci/devices/<gpu>/p2pmem/`. If that directory does not exist,
the driver never registered the pool and no userspace configuration can
produce a DMA path. Check `/proc/driver/nvidia/params` alongside it —
a truncated `RegistryDwords` means the parameter never arrived, which is
a different failure from the driver declining to register.

### Local kernel argument drift §spec:karg-drift

On each upgrade, bootc diffs the old image's `kargs.d` against the new
one. It appends what the new image added, skipping an argument already
present verbatim, and removes exact matches of what the new image dropped
(`compute_apply_kargs_diff()` in bootc's `bootc_kargs.rs`). A local
append or delete outranks the image, and `kargs.d` cannot remove an
argument it never added. The running command line is therefore not a
description of the image, and the two drift apart silently.

`rpm-ostree kargs` on molecule, 2026-11-13:

```text
rhgb quiet root=… rootflags=subvol=root rw ostree=…
intel_iommu=on amd_iommu=on systemd.show_status=1
nvidia.NVreg_RestrictProfilingToAdminUsers=0 iommu=pt
```

`/proc/cmdline` matches. The 2026-08-31 snapshot also carried
`nvidia-drm.modeset=1`, `nvidia.NVreg_EnableResizableBar=1` and
`iomem=relaxed`. The first two left with this image's `kargs.d`.
`iomem=relaxed`, which nothing in this repository ever set, is gone from
the command line, so the operator step recorded for it is done.

One entry is local state:

- `iommu=pt` — appended by hand to repair the AJA-era deletion
  (§spec:decklink-capture). Its position after the NVIDIA parameter,
  rather than beside `intel_iommu=on`, is what marks it local. The image
  carries the same argument (§spec:iommu-mode), so the operator does
  nothing. The upgrade that brings it finds `iommu=pt` already present
  and adds no second copy. From then on the image owns it: a later image
  that drops it from `10-iommu.toml` removes it here too. After the
  upgrade, `rpm-ostree kargs` and `/proc/cmdline` shall each show
  `iommu=pt` exactly once. That holds only for a bootc upgrade, since
  rpm-ostree does not apply `kargs.d` (§spec:image-updates). If it
  shows twice, remove one copy with `rpm-ostree kargs --editor`.

A bootc upgrade across the same change removes `amd_iommu=on`, because
the previous image's `kargs.d` added it and this one drops it
(§spec:iommu-mode). An rpm-ostree upgrade leaves it in place, and the
machine needs the operator step in §spec:karg-reconcile.

`rhgb` and `quiet` survive from the base image, against the intent of
`20-verbose-boot.toml`; `build.sh` documents
`rpm-ostree kargs --delete=quiet --delete=rhgb` as a first-boot step that
was never run. Harmless, and recorded so the comparison is complete.

A media CPU partition (§spec:media-cpu-partition) adds local arguments on
purpose. They describe one machine's cores, so they belong to the machine,
and `ujust check-media-cores` reports them as such. P2P PCIe mode
(§spec:p2p-pcie) adds one more for the same reason, its root ports, and
`ujust check-p2p-pcie` reports it.

Compare `rpm-ostree kargs` against `build_files/build.sh` after any
incident that prompts a configuration change, and treat an unexplained
argument as drift rather than as intent.

### NVIDIA module parameters are kernel args §spec:nvidia-params-as-kargs

Module options this image adds under `/etc/modprobe.d/` never reach the
NVIDIA driver. `nvidia.ko` loads from the initramfs, seconds before
`initrd-switch-root`, and that initramfs is generated in the ublue base
image — so it captures the base's `/usr/lib/modprobe.d` and nothing
`build.sh` writes afterwards.

The evidence is a clean split in `/proc/driver/nvidia/params`: options
from the base image's `/usr/lib/modprobe.d/nvidia.conf`
(`PreserveVideoMemoryAllocations`, `UseKernelSuspendNotifiers`,
`TemporaryFilePath`) all apply, while every option this image added under
`/etc/modprobe.d/` reads back as its default.

Every parameter this image sets therefore ships as a karg in
`/usr/lib/bootc/kargs.d/40-nvidia-params.toml`, matching the existing
`nvidia-drm.modeset=1`; kernel command line parameters bind at module load
regardless of where the module came from.

A parameter whose value contains `;` cannot use that route
(§spec:static-bar1-p2pdma). Delivering one takes `/usr/lib/modprobe.d/`,
which puts no bootloader in the path, plus an initramfs regeneration in
this layer so the file is read at all, plus an `lsinitrd` assertion so a
delivery failure fails the build rather than surfacing after a reboot. The
image carried all three for `RMForceStaticBar1` and dropped them with it,
so no parameter needs that route today and the build runs no dracut.

This subsumes the profiling option added for Nsight/CUPTI, which was
inert for the same reason — `RmProfilingAdminOnly` read back as `1`
despite `NVreg_RestrictProfilingToAdminUsers=0` in `/etc/modprobe.d/`.

Anything added to `/etc/modprobe.d/` for a module the initramfs loads is
silently ineffective. Check `/proc/driver/nvidia/params`, not the file.

### Verification

Historical. Confirmed working on 2026-08-03, kernel 7.1.5-101, driver
610.43.03, and not reproducible on kernel 7.1.10-200 with driver 610.57.04,
where the pool reads empty. The image no longer ships the configuration
(see Backed out); what follows records the state at the point it worked.

The driver registered BAR1 with the kernel P2PDMA layer —
`/sys/bus/pci/devices/0000:41:00.0/p2pmem/` existed *and the pool was
populated*, so AUTO did engage static BAR1 and write-combine was off.
`/proc/driver/nvidia/params` read
`RegistryDwords: "RMForceStaticBar1=2;RmForceDisableIomapWC=1"`,
`EnableResizableBar: 1`, `RmProfilingAdminOnly: 0`.

End-to-end transfers with `allow_compat_mode: false`, so a fallback
would error rather than report success:

| Test (8 GiB, 4 MiB IO, 8 threads, XFS on NVMe) | Result |
| --- | --- |
| `gdsio -x 0 -I 0` (read) | `XferType: GPUD` 3.266 GiB/s |
| `gdsio -x 0 -I 1` (write) | `XferType: GPUD` 3.005 GiB/s |
| `gdsio -x 1 -I 0` (CPU control) | `XferType: CPUONLY` 3.269 GiB/s |

#### Do not use gdscheck as the acceptance test

`gdscheck -p` reports `NVMe : compat` on a working configuration. Its
storage rows describe the `nvidia-fs` path, which this image
deliberately does not have. A reviewer following it would conclude the
feature failed. The signals that mean something are the `p2pmem/`
directory and `gdsio` reporting `XferType: GPUD`.

`gdscheck` remains useful for the GPU and platform rows, and its
`iommu=on/pt` warning is worth reading — but that warning did not
predict failure here.

The `p2pmem/` directory alone is too weak a signal, and this section
originally treated it as sufficient. The directory is created with the
sysfs group and survives a pool that holds nothing: on driver 610.57.04 it
is present while `p2pmem/size`, `p2pmem/available` and `p2pmem/published`
all read `0`. A restored configuration shall be accepted on `p2pmem/size`
greater than zero *and* `gdsio` reporting `XferType: GPUD`, never on the
directory.

#### The storage device is the bottleneck, not the topology

GPUD and CPU paths measure the same because the drive is saturated,
not because P2PDMA is inactive. The XFS volume sits on
`0000:22:00.0`, a Samsung PM981-class part whose link maxes at
Gen3 x4 (8 GT/s) ≈ 3.5 GB/s; measured throughput is at that ceiling.
The Gen4 980 PRO on `0000:21:00.0` is the boot drive and carries
btrfs, which GDS cannot use.

The value of GDS here is therefore not peak throughput but that the
bytes never traverse host RAM or CPU cores. Raising the ceiling means a
Gen4/Gen5 part on the data volume — not RAID0, which NVIDIA does not
support with p2pdma, and not slot changes.

### Resolved questions

- **Is `iommu=pt` enough?** Yes. Verified working with
  `intel_iommu=on amd_iommu=on iommu=pt` and KASLR active. NVIDIA's
  `iommu=on/pt` warning and the KASLR known-issue both proved
  non-blocking on this platform, so neither `iommu=off` nor `nokaslr`
  is needed — and the §spec:virtualization passthrough capability is retained.
- **Filesystem coverage.** Unchanged and still a real constraint: GDS
  applies only to the XFS volume. The btrfs root qualifies for neither
  `p2pdma` nor `nvfs`.
- **Same-root-complex co-location.** Not worth pursuing. `0000:40` has
  exactly two root ports wired to slots — the GPU and the ConnectX-6 —
  with `07.1`/`08.1` leading to AMD internal functions, so co-locating
  an NVMe means displacing the ConnectX-6 (§spec:st2110) from the GPU's
  host bridge. It would not change the mapping class either:
  `PCI_P2PDMA_MAP_BUS_ADDR` needs a common upstream bridge, i.e. a PCIe
  switch, and separate root ports under one host bridge still yield
  `THRU_HOST_BRIDGE`. Bifurcation creates root ports, not a switch.
  NUMA is moot — single node, `numa_node=-1` on every device.

## Cross-release bootc switch §spec:cross-release-switch

*Status: in progress*

### Problem

`bootc switch` onto this image from Bluefin `:stable` left the machine
with no graphical login and no system bus. Observed on mr-plywood,
2026-08-15, switching from `bluefin-nvidia-open:stable` (Fedora 44)
onto this image while it tracked `base-nvidia:gts` (Fedora 43) — a
switch backwards across a major release.

The image has since moved to `:latest` (§spec:base-image), so the same
switch is now Fedora 44 onto Fedora 44. Whether that alone resolves
this is untested.

`/etc/selinux/targeted` carries the label `semanage_store_t` where
`file_contexts` maps that path to `selinux_config_t`. Nothing can
traverse the policy store, and three failures follow on every boot:

- `dbus-broker` exits 1 on
  `Access denied in /etc/selinux/targeted/contexts/dbus_contexts`,
  retries to its start limit, and leaves the system bus down. Without
  the bus, NetworkManager does not start either, so the machine also
  drops off the network.
- `systemd-logind` logs
  `Failed to initialize SELinux labeling handle: Permission denied`
  and fails to start.
- greetd, in `xdm_t`, is denied `search` on the directory, so
  `pam_selinux` reports `Unable to get valid context` and
  `pam_open_session` returns `SESSION_ERR`. The greeter accepts the
  password and returns to its own prompt.

Authentication itself succeeds throughout — `pam_unix` opens the
session before the session stack fails. A permissive boot confirms the
account is complete: every consequential denial names
`semanage_store_t`, across `greetd`, `dbus-broker`, `systemd-logind`,
`systemd-resolved`, `systemd-localed`, `systemd-hostnamed`,
`sshd-session` and `sshd-auth`. No second cause hides behind the first.

### Established

- The image is not the source. `/usr/etc/selinux/targeted` in the same
  deployment carries the correct label, and a machine installed from
  this image and upgraded within it does not show the defect.
- The `file_contexts` rules are byte-identical between Fedora 43 and
  44, so a changed policy rule does not explain the difference.
- `semanage.conf` sets `store-root=/etc/selinux`, making
  `/etc/selinux/targeted` the libsemanage store directory.
  `semanage_store_t` is the type libsemanage places on a store, while
  `file_contexts` reserves it for `active`, `tmp` and `previous`. The
  two conventions disagree about this path.
- `restorecon` reports relabelling the directory, and the label reads
  `semanage_store_t` immediately afterwards — from a shell, and from a
  oneshot unit ordered ahead of every consumer. The repair does not
  hold.
- The merged `/etc` is written by `ostree-finalize-staged.service` from
  its `ExecStop`, during the shutdown preceding first boot. Until then
  the staged deployment holds the image's own `/etc`, carrying neither
  the local accounts nor the defect, so no pre-boot repair is possible.

### Open questions

- What re-applies `semanage_store_t` after `restorecon`? A pass
  relabelling `mtab`, `os-release`, `resolv.conf`, `credstore`,
  `pam.d`, `polkit-1/rules.d` and `selinux/targeted` lands within one
  coarse-clock tick early in boot, but the writer is unidentified and a
  boot-ordered `restorecon` does not survive it.
- Does this reproduce on a same-release switch? Now that
  §spec:base-image tracks `:latest`, the next attempt answers this
  directly: a clean switch implicates the release gap, a repeat rules
  it out and leaves the relabel writer as the whole story.

### Design

Unresolved, and deliberately unimplemented. A boot-time `restorecon`
unit was tried on the affected machine and did not hold, so shipping
one would encode a repair the evidence does not support.

Retesting the switch on the current image comes first, since the
release gap is the one variable that changed and costs nothing to
retry.

Install media (§spec:install-media) avoids the failure rather than
patching it: a fresh install writes the image's own `/etc` with no
merge from a foreign release. That is the supported path for a new
machine until this is understood. Booting with `enforcing=0` restores
a working system on a machine already in this state, at the cost of
running without SELinux.

## Rootless container enabling config for local Kubernetes §spec:rootless-k8s-enabling

*Status: in progress*

### Problem

Local Kubernetes development with `kind` on rootless podman fails out
of the box, in three places.

Cluster networking fails after the cluster boots (#63). Nodes reach
Ready and Deployments schedule, but CoreDNS stays `0/1` with
`plugin/ready: Plugins not ready: "kubernetes"`, because it cannot reach
the API server. In-cluster name resolution fails, and workloads that
reach each other by Service name crash-loop. `kind`'s rootless guide
names the likely cause: a rootless container cannot load kernel modules,
and without `ip_tables`, `iptable_nat`, `ip6_tables` and `ip6table_nat`
loaded on the host, cluster networking components break. On molecule,
none of the four is loaded at boot. The cause is unconfirmed until a
cluster resolves names with the modules loaded.

A second limit bites before `kind` is even installed. The kernel caps
inotify instances per user at 128 by default. Every `conmon` — one per
podman container — holds an instance, alongside editors, direnv, and
file watchers; a `kind` cluster adds one per node container. The cap is
reached under an ordinary development session: podman logs
`conmon: Failed to create inotify fd` and starts containers whose
monitor cannot watch their exit.

Third, `kind` uses Docker unless `KIND_EXPERIMENTAL_PROVIDER=podman`
selects podman, and nothing on the image sets it.

The image ships the compose provider (§spec:compose-provider), and
`setup-user` installs the Kubernetes clients on the host through mise
(§spec:k8s-clients). The enabling config those clients depend on is
separate: kernel modules, sysctls and session environment are system
state only the image can set.

Reported in #62 and #63.

### Design

The image delivers the host prerequisites for rootless `kind` on podman
and leaves the binaries to `setup-user`:

- **iptables kernel modules** `ip_tables`, `iptable_nat`, `ip6_tables`
  and `ip6table_nat` shall load at boot, from a file under
  `/usr/lib/modules-load.d/`.
- **`KIND_EXPERIMENTAL_PROVIDER=podman`** shall be exported system-wide
  via `/etc/environment.d/`, matching the electron-wayland pattern
  (§spec:wayland-config), so `kind` selects podman without per-user
  shell config.
- **A raised inotify instance cap** (§spec:inotify-instance-cap), via
  `/usr/lib/sysctl.d/`.

*Why modules-load.d*: module autoloading does not reach a request made
from a rootless container's user namespace, so the host has to load the
modules before the cluster starts. Loading four small netfilter modules
on every boot costs nothing measurable on a host that already loads
`nf_tables`.

The image adds no cgroup delegation. `kind`'s rootless guide requires
the `cpu` controller, which systemd 252 and later delegates by default.
On molecule (image `latest.20260902`), the user service's
`cgroup.controllers` reads `cpu io memory pids`, from Fedora's own
`user@.service` drop-ins.

The image adds no further sysctls. `kind`'s rootless guide lists the two
inotify limits and, only for host ports below 1024,
`net.ipv4.ip_unprivileged_port_start`. A cluster can map high host
ports, so the image leaves privileged ports closed.

### Raised inotify instance cap §spec:inotify-instance-cap

`/usr/lib/sysctl.d/90-inotify.conf` sets
`fs.inotify.max_user_instances = 512`, raising the kernel default of
128 to the value `kind` documents for rootless podman. Nothing else
under `/usr/lib/sysctl.d/` or `/etc/sysctl.d/` sets the key, so the
drop-in applies uncontested at boot. Watches
(`fs.inotify.max_user_watches`) are left to the kernel, which scales
them with system memory well above the 524288 `kind` asks for.

## Crash capture §spec:crash-capture

*Status: complete*

### Problem

molecule froze hard on 2026-08-31 at 00:07:43 and left no evidence. The
journal stops mid-second: no panic, no oops, no OOM kill, no NVIDIA `Xid`,
no MCE, no fatal PCIe AER, no shutdown. The freeze came 81 seconds after an
S3 resume and 71 seconds after Discord — an Electron client, so the first
substantial GPU consumer of that session — started. The last two `phc2sys`
samples show the system clock losing 5.2 ms against both NIC hardware
clocks, a common-mode error that means the machine was already stalling a
second before it went silent. Boots -7 through -2 all ended in clean
shutdowns, so this is not the machine's habit.

None of that is diagnosable after the fact, and the reason is configuration
rather than bad luck. The capture chain is already complete: `pstore`
registers the firmware-backed ERST backend, `/sys/fs/pstore` is mounted,
and the base image enables `systemd-pstore.service`, which copies any
record into `/var/lib/systemd/pstore` on the next boot. What was missing is
anything that converts a hang into a panic for pstore to capture.
`kernel.panic_on_oops`, `kernel.hardlockup_panic` and
`kernel.softlockup_panic` all read `0`, and `kernel.sysrq` read `16` —
emergency sync alone, so the keyboard offered no way to dump task state or
to bring the machine down cleanly. `/var/lib/systemd/pstore` does not
exist, which is consistent: nothing has ever panicked here.

### Design

`/usr/lib/sysctl.d/91-crash-capture.conf` closes that gap, sitting
alongside `90-inotify.conf` (§spec:inotify-instance-cap). No kernel arg and
no new service is involved; the backend and the collector are already
present and only the policy sysctls were absent.

### Crash capture sysctls §spec:crash-capture-sysctls

| Setting | Value | Default | Reason |
| --- | --- | --- | --- |
| `kernel.sysrq` | `1` | `16` | All SysRq functions. `Alt+SysRq+w` dumps blocked tasks and `Alt+SysRq+l` backtraces every CPU into the log while the machine is still wedged; REISUB brings down one that is past saving. |
| `kernel.hardlockup_panic` | `1` | `0` | A CPU that stopped answering the NMI watchdog is already fatal. Panicking records why. |
| `kernel.panic_on_oops` | `1` | `0` | An oops leaves the kernel undefined. Panic while the trace can still be written. |
| `kernel.panic` | `20` | `0` | Reboot 20 s after a panic. `0` leaves the machine dead at the panic screen, and pstore holds the trace either way. |

`kernel.softlockup_panic` stays at `0`. A soft lockup is 20 s in the kernel
without scheduling, which heavy DMA from the DeckLink
(§spec:decklink-capture) or the ConnectX-6 can reach on a machine that is
not wedged, so enabling it trades a silent freeze for spurious reboots. It
should be raised for the duration of a bisect and lowered afterwards.

### Verification

Read the values back after a reboot onto the image:

```console
$ sysctl kernel.sysrq kernel.panic kernel.panic_on_oops kernel.hardlockup_panic
kernel.sysrq = 1
kernel.panic = 20
kernel.panic_on_oops = 1
kernel.hardlockup_panic = 1
```

Whether ERST records a panic on this board is untested — no panic has
occurred since the backend was noticed. `echo c > /proc/sysrq-trigger`
forces one and is the only way to test it, at the cost of a deliberate
crash. Run it on an idle machine, then check `/var/lib/systemd/pstore` on
the next boot.

### Open questions

- Does the 2026-08-31 freeze recur, and what caused it? It is
  unattributed. The S3 resume path, the 610.57.04 driver and 7.1.10-200
  kernel that landed together on 2026-08-28, and the first GPU client
  after resume are all candidates, and no evidence separates them.
  §spec:display-deep-sleep records a related but distinct failure —
  display DPMS cycling killing Electron clients, traced to the monitor
  rather than the GPU. That one lost applications; this one lost the
  machine.
- Is the same day's driver segfault related? `bm_workbench` took SIGSEGV
  inside `libnvidia-eglcore.so.610.57.04` at 13:00 on 2026-08-30, eleven
  hours earlier. Same driver, same GPU stack, no established link.

## Out of scope §spec:out-of-scope

*Status: complete*

- **GDS userspace**: `libcufile`, `libcufile_rdma`, and `gdscheck` are
  CUDA toolkit components. They install with CUDA in the consuming
  environment (pip wheel or userbox); the image provides only the
  kernel module (§spec:gpudirect-storage).
- **User dotfiles**: Managed by chezmoi in a separate repo. This image
  provides system-wide defaults via `/etc/skel/`, `/etc/xdg/`, and
  `/etc/profile.d/`. Users override in `~/.config/`.
- **Userbox Containerfile**: Lives in repentsinner/userbox. This spec
  covers the image-side changes only — see §spec:userbox.
- **Flutter/FVM**: Future addition to the userbox Containerfile.
  The host image provides `egl-wayland` for NVIDIA-accelerated
  rendering (§spec:egl-wayland); Flutter itself runs in the userbox.
- **Flatpak apps beyond Bitwarden**: User-installed via
  `flatpak install --user`.
- **Kubernetes client binaries in the image**: `setup-user` installs
  them per user (§spec:k8s-clients). The compose provider
  (§spec:compose-provider) and the enabling config for rootless `kind`
  on podman (§spec:rootless-k8s-enabling) are in scope.
