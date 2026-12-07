#!/bin/bash
# State of the `llm` server for the Local Models gadget, as key=value lines.
#   state=active|activating|inactive|failed   (the llm.service user unit)
#   model=<id>      the selected model (the one loaded when state is active)
#   network=1       serving on the LAN
#   health=<code>   /health of llama-server or Strata: 200 ready, 503 (or no answer) still loading
#   busy=1          a request is being processed
st=$(systemctl --user is-active llm 2>/dev/null)
echo "state=$st"
f=$HOME/.local/state/llm/current
net=0
if [ -f "$f" ]; then
    echo "model=$(head -1 "$f")"
    tail -n +2 "$f" | grep -qxE -- '-{0,2}network' && net=1 && echo network=1
fi
if [ "$st" = active ]; then
    url=http://127.0.0.1:11434
    # in network mode with ~/.config/llm/api-key, /slots and /status want a key too
    auth=()
    keyfile=${XDG_CONFIG_HOME:-$HOME/.config}/llm/api-key
    if [ "$net" = 1 ] && [ -s "$keyfile" ]; then
        key=$(grep -m1 -v '^[[:space:]]*$' "$keyfile" | tr -d '[:space:]')
        auth=(-H "Authorization: Bearer $key")
    fi
    echo "health=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 "$url/health")"
    # llama-server: /slots has "is_processing":true. Strata's /slots stays false
    # while it generates, but its /status says "busy": true.
    if curl -s --max-time 1 "${auth[@]}" "$url/slots" | grep -qE '"is_processing": *true' ||
       curl -s --max-time 1 "${auth[@]}" "$url/status" | grep -qE '"busy": *true'; then
        echo busy=1
    fi
fi
exit 0
