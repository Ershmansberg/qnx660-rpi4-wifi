#!/bin/sh
# QNX 6.6 WiFi bring-up for BCM43455 SDIO (bwfm) on RP4; loaded into the
# existing io-pkt-v6-hc started by qstart (Ethernet genet0 is on the same stack).
export PATH=/dev/shmem/app:/proc/boot:/bin:/usr/bin:/sbin:/usr/sbin
export LD_LIBRARY_PATH=/dev/shmem/app:/proc/boot:/lib:/usr/lib:/lib/dll

exec >> /dev/shmem/wifi.log 2>&1
echo "=== WiFi start (QNX 6.6) ==="
date 2>&1

if [ ! -e /dev/socket ]; then
    echo "WiFi: /dev/socket missing (io-pkt not running)"
    exit 0
fi

if mount -T io-pkt -o fwdir=/proc/boot,conf=/proc/boot/wifi.conf,verbose=1 /dev/shmem/app/devnp-bwfm.so; then
    echo "WiFi: bwfm driver loaded"
else
    echo "WiFi: mount -T io-pkt devnp-bwfm.so failed"
fi

i=0
while [ $i -lt 20 ]; do
    if ifconfig bwfm0 >/dev/null 2>&1; then
        echo "WiFi: bwfm0 present after $i s"
        break
    fi
    sleep 1
    i=$((i+1))
done

ifconfig bwfm0 up
# io-pkt 6.6 has the same dual-interface same-subnet ARP check as 7.0:
# keep FIB 0 and add FIB 1 so ARP input falls through to the empty FIB and
# answers on bwfm0.
ifconfig bwfm0 addfib 1

i=0
while [ $i -lt 30 ]; do
    if ifconfig bwfm0 2>/dev/null | grep "status: active" >/dev/null 2>&1; then
        echo "WiFi: joined after $i s"
        break
    fi
    sleep 1
    i=$((i+1))
done
ifconfig bwfm0

rm -f /dev/shmem/dhclient-wifi.leases /dev/shmem/dhclient-wifi.pid /dev/shmem/dhclient-wifi.out /dev/shmem/dhclient-wifi-script.log
dhclient -m -lf /dev/shmem/dhclient-wifi.leases -pf /dev/shmem/dhclient-wifi.pid -nw -sf /dev/shmem/app/dhclient-script-wifi bwfm0 > /dev/shmem/dhclient-wifi.out 2>&1

WIFI_IP=
i=0
while [ $i -lt 30 ]; do
    sleep 1
    WIFI_IP=$(ifconfig bwfm0 2>/dev/null | grep 'inet ' | grep -v 'inet 0.0.0.0' | cut -d' ' -f2 | head -1)
    if [ -n "$WIFI_IP" ]; then
        echo "WiFi: DHCP bwfm0 $WIFI_IP"
        break
    fi
    i=$((i+1))
done
if [ -z "$WIFI_IP" ]; then
    echo "WiFi: DHCP failed"
fi
ifconfig bwfm0
echo "--- dhclient-script-wifi.log ---"
cat /dev/shmem/dhclient-wifi-script.log 2>&1
echo "--- dhclient-wifi.out ---"
cat /dev/shmem/dhclient-wifi.out 2>&1
echo "=== WiFi start done ==="
