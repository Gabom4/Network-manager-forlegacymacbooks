# NetworkManager patch: eduroam on Broadcom `wl` Wi-Fi

A one-change rebuild of Ubuntu's NetworkManager package that lets Macs and PCs
using the proprietary Broadcom `wl` Wi-Fi driver connect to eduroam (and other
WPA2-Enterprise networks) from the normal Wi-Fi menu.

## The problem

On an affected machine, eduroam never connects. NetworkManager keeps retrying and
reports misleading errors such as *"The Wi-Fi network could not be found"* or
*"Secrets were required, but not provided"*, even though the network shows up in
the list with good signal and your username and password are correct. The kernel
log shows the real cause:

```
ERROR @wl_set_key_mgmt :
wlp2s0: Association request to the driver failed
```

Why it happens:

1. Many eduroam access points offer two kinds of 802.1X login: plain **802.1X**
   and the newer **802.1X-SHA256**. PMF (802.11w) is optional, not required.
2. Since 2018, NetworkManager always asks `wpa_supplicant` for both
   (`key_mgmt=WPA-EAP WPA-EAP-SHA256`) whenever the supplicant supports PMF, which
   every modern `wpa_supplicant` does. The connection's `pmf` setting doesn't stop
   this, so setting `pmf disable` does **not** help.
3. When both are on offer, `wpa_supplicant` prefers SHA256.
4. The Broadcom `wl` driver only understands plain 802.1X and WPA-PSK. It rejects
   SHA256 outright, so the connection fails before your login is even tried.

The driver itself is fine: a `wpa_supplicant` told to use only `key_mgmt=WPA-EAP`
connects at full speed. The only obstacle is NetworkManager adding SHA256, and it
has no setting to turn that off. The driver can't be fixed instead, because the
part that would need changing is closed-source firmware.

## Who this applies to

You're affected if **all** of these are true:

- **Your Wi-Fi uses the proprietary Broadcom `wl` driver** (packages
  `broadcom-sta-dkms` or `bcmwl-kernel-source`). Check with:
  ```bash
  lsmod | grep -w wl          # any output means wl is loaded
  lspci -nn -d 14e4:          # shows your Broadcom chip and PCI ID
  ```
- **You connect to a WPA2-Enterprise (802.1X) network that advertises
  802.1X-SHA256.** Many eduroam deployments do. Home WPA2-Personal networks
  normally work without this patch.
- **You use NetworkManager** (Ubuntu, Linux Mint, Pop!_OS, Debian, Fedora and
  most desktop distros). The build scripts here are for Ubuntu/Debian packaging.
  The patch itself applies to NetworkManager's source anywhere.

### Hardware

The bug is in code shared by every chip the `wl` driver supports, so it isn't
limited to one model. In practice, most affected people are on these Macs:

| Broadcom chip (PCI ID) | Example Macs | Open-source alternative? |
|---|---|---|
| **BCM4331** (`14e4:4331`) | MacBook Pro 2011–2012 (MacBookPro8,x and 9,x), first-generation 15" Retina MacBook Pro (MacBookPro10,1) | `b43`, but in practice 2.4 GHz only and limited to old 802.11g speeds |
| **BCM4360** (`14e4:4360`, `14e4:43a0`) | MacBook Pro late 2013–2015 (MacBookPro11,x), MacBook Air 2013–2017 | None: `wl` is the only driver |
| BCM4311/4312/4313/4321/4322/43224/43225/43227/43228, BCM4352 | Older MacBooks and many PC laptops with Broadcom Wi-Fi | Varies |

The model list is a guide drawn from community reports, not an exhaustive list.
The `lspci` / `lsmod` check above is what counts.

## What the patch does

`patches/no-sha256-akms.patch` changes one function in
`src/core/supplicant/nm-supplicant-config.c` so that NetworkManager never asks for
`WPA-EAP-SHA256` or `WPA-PSK-SHA256`. Neither works with `wl`. Everything else is
left exactly as Ubuntu ships it. After the patch, NetworkManager's log shows:

```
Config: added 'key_mgmt' value 'WPA-EAP'
```

The rebuilt packages get a `+eduroam1` version suffix, so you can always tell
they're installed (`apt policy network-manager`).

**Limitation:** don't set a Wi-Fi profile to `pmf required`. In that mode
NetworkManager relies on the SHA256 types this patch removes, so it would have
no key type left to ask for. The `wl` driver can't do PMF anyway.

## Getting it

Either download the latest release from the
[Releases page](https://github.com/Gabom4/Network-manager-forlegacymacbooks/releases)
and check it against the published checksums:

```bash
sha256sum -c SHA256SUMS --ignore-missing
tar xf network-manager-wl-eduroam-*.tar.gz && cd network-manager-wl-eduroam-*/
```

or clone the repository:

```bash
git clone https://github.com/Gabom4/Network-manager-forlegacymacbooks.git
cd Network-manager-forlegacymacbooks
```

The release files contain only the scripts and the patch. You build the packages
yourself on your own machine (next section), so no prebuilt binaries are involved.

## Build and install

Tested on Linux Mint 22.3 (Ubuntu 24.04 "noble"), NetworkManager
`1.46.0-1ubuntu2.9`.

```bash
sudo ./prepare-build-deps.sh      # once: enables Ubuntu source packages, installs build tools
./build.sh                        # downloads source, applies the patch, builds into build/
sudo ./install.sh                 # installs the 4 packages, holds them, restarts NetworkManager
```

`build.sh` takes the Ubuntu package version as an optional argument (default
`1.46.0-1ubuntu2.9`). Building takes roughly 30–60 minutes on an older dual-core
laptop. On other Ubuntu releases, set `SERIES` (for example
`sudo SERIES=jammy ./prepare-build-deps.sh`).

`install.sh` installs and holds these packages, all built from the same source:
`network-manager`, `libnm0`, `gir1.2-nm-1.0` and
`network-manager-config-connectivity-ubuntu`.

Check that it worked:

```bash
journalctl -u NetworkManager | grep "key_mgmt"   # should show 'WPA-EAP' with no SHA256
journalctl -k | grep wl_set_key_mgmt            # should print nothing
```

## Setting up eduroam

Get your institution's settings and CA certificate from its eduroam CAT installer
([cat.eduroam.org](https://cat.eduroam.org)). The example below is for TTLS/PAP:
replace the placeholders with your own values (PEAP/MSCHAPv2 setups change `eap`
and `phase2-auth`).

```bash
sudo install -m 644 ca.pem /etc/NetworkManager/eduroam-ca.pem
nmcli connection add type wifi con-name eduroam ssid eduroam \
  wifi-sec.key-mgmt wpa-eap wifi-sec.pmf disable \
  802-1x.eap ttls 802-1x.phase2-auth pap \
  802-1x.identity "user@example.edu" 802-1x.anonymous-identity "anonymous@example.edu" \
  802-1x.ca-cert /etc/NetworkManager/eduroam-ca.pem 802-1x.domain-suffix-match example.edu
nmcli --ask connection up eduroam
```

`--ask` prompts for your password, so it never ends up in your shell history.
After that, eduroam connects automatically and appears in the Wi-Fi menu like any
other network. Always set the CA certificate and domain match: without them, a
fake "eduroam" hotspot can collect your password.

## Keeping it working

The packages are **held**, so system updates won't replace them. That also means
NetworkManager **gets no security updates** while the hold is on, so check now
and then whether Ubuntu has released a newer version (`apt policy network-manager`).

To move to a newer Ubuntu version:

```bash
sudo apt-mark unhold network-manager libnm0 gir1.2-nm-1.0 network-manager-config-connectivity-ubuntu
rm -rf build
./build.sh <new-version>          # e.g. 1.46.0-1ubuntu2.10
sudo ./install.sh
```

If `quilt push` fails during the build, the new source has changed around the
patched lines and the patch needs updating.

## Going back to stock NetworkManager

Unhold the packages, then install the stock version. eduroam will stop working
again on `wl` hardware.

```bash
sudo apt-mark unhold network-manager libnm0 gir1.2-nm-1.0 network-manager-config-connectivity-ubuntu
V=1.46.0-1ubuntu2.9   # or whatever stock version `apt policy network-manager` lists
sudo apt install --allow-downgrades network-manager=$V libnm0=$V gir1.2-nm-1.0=$V network-manager-config-connectivity-ubuntu=$V
```

If Ubuntu has since released a newer version than the patched one, a plain
`sudo apt upgrade` after unholding does the same thing.

## References

- NetworkManager change that requests SHA256 regardless of the `pmf` setting:
  [supplicant: set key_mgmt independent of pmf value](https://mail.gnome.org/archives/networkmanager-list/2018-January/msg00065.html)
- Follow-up that limits it to supplicants with PMF support (all modern ones):
  [wifi: enable WPA-*-SHA256 AKMs only when the supplicant supports them](https://mail.gnome.org/archives/networkmanager-list/2018-January/msg00096.html)
- Chips supported by the `wl` driver: [Debian wiki: wl](https://wiki.debian.org/wl),
  [Arch wiki: Broadcom wireless](https://wiki.archlinux.org/title/Broadcom_wireless)
