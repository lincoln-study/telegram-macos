#!/usr/bin/env bash
# The client while the network goes away and comes back: on Windows the adapter is switched off, on Linux a link of a network namespace
set -uo pipefail
lab=$(cd "$(dirname "$0")" && pwd)
mkdir -p result
result=$PWD/result
. "$lab/env.sh"
cd client
bin=$(swift build --show-bin-path)
if command -v cygpath > /dev/null; then
  bin=$(cygpath -u "$bin")
  cp host/gpui/target/release/loom_gpui.dll "$bin/"
  timeout 1500 powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$lab/network.ps1")" -App "$(cygpath -w "$bin/ClientApp.exe")" -Result "$(cygpath -w "$result")" -Data "$(cygpath -w "$result/../data")"
  code=$?
  cat "$result"/network-adapters.txt
  for mode in on off; do echo "== network service $mode"; sort "$result/network-$mode-steps.txt" "$result/network-$mode.txt" | tr -d '\r' | grep -E '^[0-9]{2}:'; done
  exit $code
fi
outside=$(ip route show default | awk '{ print $5; exit }')
sudo ip netns add client
for n in 1 2; do
  sudo ip link add "lab$n" type veth peer name "net$n" netns client
  sudo ip addr add "10.77.$n.1/24" dev "lab$n"
  sudo ip link set "lab$n" up
  sudo ip -n client addr add "10.77.$n.2/24" dev "net$n"
done
sudo ip -n client link set lo up
sudo sysctl -q net.ipv4.ip_forward=1
sudo iptables -t nat -A POSTROUTING -s 10.77.0.0/16 -o "$outside" -j MASQUERADE
sudo iptables -I FORWARD -s 10.77.0.0/16 -j ACCEPT
sudo iptables -I FORWARD -d 10.77.0.0/16 -j ACCEPT
sudo mkdir -p /etc/netns/client
echo 'nameserver 1.1.1.1' | sudo tee /etc/netns/client/resolv.conf > /dev/null
sudo ip netns exec client sudo -u "$USER" env "PATH=$PATH" "LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}" "HOME=$HOME" xvfb-run -a -s "-screen 0 1300x600x24" python3 -I "$lab/links.py" "$bin" "$PWD/app/fixtures" "$result"
code=$?
cat "$result"/network-*-steps.txt
exit $code
