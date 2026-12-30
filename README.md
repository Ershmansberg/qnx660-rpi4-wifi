# QNX 6.6 Raspberry Pi 4 WiFi Driver (BCM43455 SDIO, io-pkt)

WiFi driver for the Broadcom BCM43455 (CYW43455) SDIO chip on Raspberry Pi 4
(BCM2711), built for QNX Neutrino 6.6 (`armle-v7`) and the QNX `io-pkt`
network stack. The package contains the NetBSD `bwfm(4)` driver with a polled
BCM2711 SDHCI host, probe/firmware-load utilities, DHCP/startup scripts and a
configuration template.

QNX SDK binaries, headers, firmware, logs and prebuilt artifacts are not
included.

## Files

- `src/sdhc.c`, `src/sdhc.h` — polled SDHCI host for the Arasan SDIO controller
  at `0xfe300000`, GPIO34–39 ALT3, WL_ON expgpio 1, clock setup and PIO
  transfers.
- `src/wifi-probe.c` — SDIO/CYW43455 probe utility.
- `src/wifi-fwload.c`, `src/bwfm_chip.c`, `src/fwcompat.h` — CYW43455 firmware
  load tool and compatibility layer.
- `src/bwfm/` — NetBSD `bwfm` sources and QNX io-pkt glue (`if_bwfm_qnx.c`,
  `bwfm_qnx.c`, `bwfm_qnx.h`, headers).
- `scripts/wifi_start.sh` — example WiFi bring-up for QNX 6.6; includes the
  `ifconfig bwfm0 addfib 1` workaround for dual-interface same-subnet ARP.
- `scripts/dhclient-script`, `scripts/dhclient-script-wifi` — DHCP scripts with
  renew-safe address handling (skip `ifconfig` when the IP is already present).
- `wifi.conf.example` — configuration template; real `wifi.conf` is private.
- `build-wifi.ps1` — standalone build script.
- `LICENSE`, `NOTICE` — Apache-2.0 license and provenance notes.

## Build

Requirements:
- QNX SDP 6.6 with `armle-v7` target and
  `arm-unknown-nto-qnx6.6.0eabi-gcc`;
- PowerShell 5+.

```powershell
.\build-wifi.ps1 -SdkRoot C:\qnx660
```

`SdkRoot` defaults to `C:\qnx660` or the `QNX660_SDK` environment variable.

Outputs in `out/`: `devnp-bwfm.so`, `wifi-probe`, `wifi-fwload` (logs in
`out/logs/`; `out/` is gitignored).

## Firmware and configuration

Firmware is not included. Provide the three BCM43455 files from your
Broadcom/Raspberry Pi firmware package (for example the `linux-firmware`
`brcm/brcmfmac43455-sdio.*` files) and place them in a directory readable by
io-pkt (for example `/proc/boot` or `/etc/firmware` in your IFS).

Copy `wifi.conf.example` to `wifi.conf` and fill in your WPA2 SSID/passphrase;
pass its path via the driver option `conf=`. WPA2 is handled by the `bwfm`
firmware supplicant.

## Usage on QNX 6.6

On QNX 6.6 executables in the IFS are typically copied to `/dev/shmem/app`
before execution. Put `devnp-bwfm.so`, `wifi_start.sh` and
`dhclient-script-wifi` in that directory (or your `/lib/dll`/`/sbin`), and the
firmware plus `wifi.conf` in `/proc/boot` (or `/etc/firmware`).

1. Start Ethernet io-pkt (existing board setup):

```sh
io-pkt-v6-hc -d genet &
```

2. Load and start WiFi:

```sh
mount -T io-pkt -o fwdir=/proc/boot,conf=/proc/boot/wifi.conf,verbose=1 \
    /dev/shmem/app/devnp-bwfm.so
ifconfig bwfm0 up
ifconfig bwfm0 addfib 1
```

Why `addfib 1`: on QNX 6.6 io-pkt, when Ethernet and WiFi share one subnet,
ARP input on the second interface is rejected if the sender's ARP entry already
belongs to the first interface (`... on bwfm0 tried to write arp info ... on
genet0`). Adding FIB 1 to `bwfm0` makes ARP input fall through to the unused
FIB and answer on `bwfm0`.

3. Run DHCP on `bwfm0`:

```sh
dhclient -m -lf /dev/shmem/dhclient-wifi.leases \
    -pf /dev/shmem/dhclient-wifi.pid -nw \
    -sf /dev/shmem/app/dhclient-script-wifi bwfm0
```

4. `wifi_start.sh` automates the mount, join wait, `addfib`, DHCP and logging
   (`/dev/shmem/wifi.log`). It can be launched manually over SSH or spawned in
   the background by your board's startup launcher once `io-pkt` and the
   payload copies are ready.

## Verified configuration

Tested on Raspberry Pi 4 running QNX Neutrino 6.6 (`armle-v7`):
- BCM43455 chip ID `0x15264345`, firmware `7.45.234`;
- SDHCI `0xfe300000`, IRQ 158, GPIO34–39 ALT3, 250 MHz base clock, PIO;
- Ethernet DHCP and WiFi DHCP active simultaneously, ping 0% loss (30 s run),
  SSH over both interfaces, DHCP renew stable (`bwfm0 fibmask = 3`);
- firmware supplicant join in about 9–17 s depending on boot/scan state.

## License

Apache License 2.0 (`LICENSE`). Portions and third-party notices are described
in `NOTICE`; NetBSD/OpenBSD `bwfm` files retain their original ISC/BSD headers.
