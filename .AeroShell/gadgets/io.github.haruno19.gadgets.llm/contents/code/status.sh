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
if [ -f "$f" ]; then
    echo "model=$(head -1 "$f")"
    tail -n +2 "$f" | grep -qxE -- '-{0,2}network' && echo network=1
fi
if [ "$st" = active ]; then
    echo "health=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 http://127.0.0.1:11434/health)"
    curl -s --max-time 1 http://127.0.0.1:11434/slots | grep -q '"is_processing":true' && echo busy=1
fi
exit 0
