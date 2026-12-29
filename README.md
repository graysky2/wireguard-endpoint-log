# WireGuard-Endpoint-Log

Logs every new address your WireGuard peers connect from, so you can spot a stolen key.

WireGuard keeps no connection history. If someone copies a key off a lost phone or an old backup and connects overnight, how would you know? **You wouldn't. Until now.**

```
iface=wg0 peer=myphone City=Flagstaff,Arizona Country=US ISP=NorthernArizonaUniversity ASN=AS21582 endpoint=134.114.0.1 pubkey=xr4l...3TQ=
iface=wg0 peer=myphone City=Cottonwood,Arizona Country=US ISP=CABLEONE ASN=AS11492 endpoint=66.164.137.1 pubkey=xr4l...3TQ=
iface=wg1 peer=basecamp City=Kathmandu,BagmatiProvince Country=NP ISP=InternetExchangeNepal ASN=AS17412 endpoint=103.102.36.53 pubkey=8Nf/...m0=
```

A phone moving between school and home is normal. The same key showing up in a country or on a hosting provider its owner has never used is not.

- [Linux](#linux) (any distribution with systemd)
- [OpenWrt](#openwrt)

## Linux

**1. Install.** You need `git`, `make`, `curl`, `jq` and `wireguard-tools` (in EPEL on Enterprise Linux 8).

Grab the software:
```
git clone https://github.com/graysky2/wireguard-endpoint-log
cd wireguard-endpoint-log
```

Install (as root):
```
make install
systemctl daemon-reload
systemctl enable --now wireguard-endpoint-log
```

**2. Read the log.**

```
sudo journalctl -t wireguard-endpoint-log
```

**3. Name your peers (optional).** List their public keys with `sudo wg show all peers | cut -f2`, then add one key and name per line to `PEERS` in `/etc/wireguard-endpoint-log.conf`:

```
PEERS="
<public key> myphone
<public key> laptop
"
```

Without this they are logged as `peer=unnamed`.

**4. Location and ISP** are on by default, which sends each public peer address to [ipinfo.io](https://ipinfo.io). To turn them off, set `ASN=0` and `GEOIP=0` in the same file.

**5. Apply your changes.**

```
sudo systemctl restart wireguard-endpoint-log
```

To remove it, run `sudo systemctl disable --now wireguard-endpoint-log` and `sudo make uninstall`.

## OpenWrt

**1. Install.** The package is under review in [openwrt/packages#31066](https://github.com/openwrt/packages/pull/31066). Once it is available, run `apk update` and then `apk add wireguard-endpoint-log`, or the same with `opkg update` and `opkg install` on 24.10 and older. It starts on its own.

**2. Read the log.**

```
logread -e wireguard-endpoint-log
```

**3. Name your peers.** Nothing to do if they have a description in LuCI or `/etc/config/network`.

**4. Location and ISP** are on by default, which sends each public peer address to [ipinfo.io](https://ipinfo.io). To turn them off:

```
uci set wireguard-endpoint-log.main.asn=0
uci set wireguard-endpoint-log.main.geoip=0
uci commit wireguard-endpoint-log
service wireguard-endpoint-log restart
```

**5. Keep the log across reboots (optional).** The system log is in RAM. To keep a copy on a USB drive or other storage:

```
uci set wireguard-endpoint-log.main.log_file=/mnt/usb/wireguard-endpoint.log
uci commit wireguard-endpoint-log
service wireguard-endpoint-log restart
```

## Settings

In `/etc/wireguard-endpoint-log.conf` on Linux. On OpenWrt, the same names in lower case in `/etc/config/wireguard-endpoint-log`. Restart the service after a change.

| Setting | Default | Meaning |
|---------|---------|---------|
| `INTERVAL` | `2` | Seconds between checks |
| `IP_ONLY` | `1` | `0` also logs the port, and every port change |
| `ASN` | `1` | Add `ASN=`; `0` disables |
| `GEOIP` | `1` | Add `City=`, `Country=` and `ISP=`; `0` disables |
| `PEERS` | empty | Peer names (not used on OpenWrt) |
| `LOG_FILE` | unset | Also write the log, with timestamps, to this file |
| `IGNORE_CIDR` | unset | IPv4 ranges to leave out, e.g. your LAN |

Linux: `IGNORE_CIDR="10.9.10.0/24 192.168.1.0/24"`

OpenWrt: `list ignore_cidr '10.9.10.0/24'`, one line per range

## Good to know

- It logs address changes, not connects and disconnects. Every current address is logged again when the service starts.
- A stolen key used from the same address as its owner, or from an ignored range, does not show up.
- Phones change address often, and mobile carriers often show the wrong city. Trust the country and ISP more.
- A peer with a configured endpoint shows that address before it has ever connected.
- Someone on the network path can alter the address a packet appears to come from, but they cannot connect without the key.
- WireGuard running inside a container with its own network is not seen.
- Some distributions do not keep the journal across reboots. Set `LOG_FILE`, or create `/var/log/journal`.
- For aligned columns: `sudo journalctl -t wireguard-endpoint-log -o cat | column -t`

## Packaging

`make install` supports `DESTDIR`, `PREFIX` (default `/usr`), `BINDIR`, `UNITDIR` and `SYSCONFDIR` (default `/etc`). An existing config is never overwritten, and `make uninstall` leaves it in place.
