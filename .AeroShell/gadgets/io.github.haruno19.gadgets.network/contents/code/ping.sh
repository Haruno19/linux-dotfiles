#!/bin/bash
# Ping for the Network gadget, as key=value lines:
#   iface=<name>      interface of the default route (empty when offline)
#   router=<ms>       round trip to the default gateway (empty: no reply within 1 s)
#   internet=<ms>     round trip to 1.1.1.1 (empty: no reply within 1 s)
read -r _ _ gw _ iface _ < <(ip -4 route show default 2>/dev/null | head -1)
echo "iface=$iface"
[ -n "$gw" ] || exit 0
rtt() { ping -n -c1 -W1 "$1" 2>/dev/null | sed -n 's/.*time=\([0-9.]*\) ms.*/\1/p'; }
# both at once, so a lost packet costs 1 s and not 2
exec 3< <(rtt "$gw")
i=$(rtt 1.1.1.1)
r=$(cat <&3)
echo "router=$r"
echo "internet=$i"
