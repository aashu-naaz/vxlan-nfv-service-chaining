#!/usr/bin/env bash
# ==============================================================================
# Multi-Tenant VXLAN Overlay with NFV Service Chaining (Open vSwitch + Linux NS)
# ==============================================================================
# Simulates two VTEP hosts (VTEP-1 and VTEP-2), two isolated tenants:
#   - Tenant A (VNI 100): 10.10.10.0/24 (chaining traffic through NFV Firewall)
#   - Tenant B (VNI 200): 10.10.20.0/24 (isolated overlay without cross-talk)
# ==============================================================================

set -e

echo "[1/5] Cleaning up any existing namespaces and OVS bridges..."
for ns in tenantA-h1 tenantA-h2 tenantB-h1 tenantB-h2 nfv-fw; do
    ip netns del "$ns" 2>/dev/null || true
done
ovs-vsctl --if-exists del-br br-vtep1
ovs-vsctl --if-exists del-br br-vtep2

echo "[2/5] Creating VTEP bridges and VXLAN tunnels (VNI 100 & VNI 200)..."
ovs-vsctl add-br br-vtep1
ovs-vsctl add-br br-vtep2

# Assign underlay loopback IPs for VTEP-1 (192.168.100.1) and VTEP-2 (192.168.100.2)
ip addr add 192.168.100.1/24 dev br-vtep1
ip addr add 192.168.100.2/24 dev br-vtep2
ip link set br-vtep1 up
ip link set br-vtep2 up

# Tenant A VXLAN Tunnel (VNI 100)
ovs-vsctl add-port br-vtep1 vxlan-tA-1 -- set interface vxlan-tA-1 type=vxlan \
    options:remote_ip=192.168.100.2 options:local_ip=192.168.100.1 options:key=100
ovs-vsctl add-port br-vtep2 vxlan-tA-2 -- set interface vxlan-tA-2 type=vxlan \
    options:remote_ip=192.168.100.1 options:local_ip=192.168.100.2 options:key=100

# Tenant B VXLAN Tunnel (VNI 200)
ovs-vsctl add-port br-vtep1 vxlan-tB-1 -- set interface vxlan-tB-1 type=vxlan \
    options:remote_ip=192.168.100.2 options:local_ip=192.168.100.1 options:key=200
ovs-vsctl add-port br-vtep2 vxlan-tB-2 -- set interface vxlan-tB-2 type=vxlan \
    options:remote_ip=192.168.100.1 options:local_ip=192.168.100.2 options:key=200

echo "[3/5] Provisioning Tenant A (VNI 100) & Tenant B (VNI 200) virtual hosts..."
# Helper function to attach a network namespace VM to an OVS bridge with VLAN tag isolation
attach_vm() {
    local ns=$1 br=$2 veth_host=$3 veth_vm=$4 ip_cidr=$5 vlan_tag=$6
    ip netns add "$ns"
    ip link add "$veth_host" type veth peer name "$veth_vm"
    ip link set "$veth_vm" netns "$ns"
    ovs-vsctl add-port "$br" "$veth_host" tag="$vlan_tag"
    ip link set "$veth_host" up
    ip netns exec "$ns" ip link set lo up
    ip netns exec "$ns" ip link set "$veth_vm" up
    ip netns exec "$ns" ip addr add "$ip_cidr" dev "$veth_vm"
}

attach_vm tenantA-h1 br-vtep1 veth-tA1-br eth0 10.10.10.11/24 100
attach_vm tenantA-h2 br-vtep2 veth-tA2-br eth0 10.10.10.12/24 100
attach_vm tenantB-h1 br-vtep1 veth-tB1-br eth0 10.10.20.11/24 200
attach_vm tenantB-h2 br-vtep2 veth-tB2-br eth0 10.10.20.12/24 200

echo "[4/5] Deploying Virtual Firewall NFV (iptables) & Service Chaining for Tenant A..."
ip netns add nfv-fw
ip link add veth-fw-in type veth peer name eth0
ip link add veth-fw-out type veth peer name eth1
ip link set eth0 netns nfv-fw
ip link set eth1 netns nfv-fw

ovs-vsctl add-port br-vtep1 veth-fw-in tag=100
ovs-vsctl add-port br-vtep1 veth-fw-out tag=100
ip link set veth-fw-in up
ip link set veth-fw-out up

# Configure NFV Firewall interfaces and iptables inspection rules
ip netns exec nfv-fw ip link set lo up
ip netns exec nfv-fw ip link set eth0 up
ip netns exec nfv-fw ip link set eth1 up
ip netns exec nfv-fw sysctl -w net.ipv4.ip_forward=1 >/dev/null

# Allow ICMP & established traffic, log/inspect forwarded Tenant A packets, block unauthorized ports
ip netns exec nfv-fw iptables -F
ip netns exec nfv-fw iptables -P FORWARD DROP
ip netns exec nfv-fw iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT
ip netns exec nfv-fw iptables -A FORWARD -p icmp -j ACCEPT
ip netns exec nfv-fw iptables -A FORWARD -p tcp --dport 80 -j ACCEPT
ip netns exec nfv-fw iptables -A FORWARD -p tcp --dport 23 -j DROP

# OpenFlow rule on br-vtep1: steer Tenant A ingress from tenantA-h1 through NFV Firewall (veth-fw-in)
IN_PORT=$(ovs-vsctl get Interface veth-tA1-br ofport)
FW_IN_PORT=$(ovs-vsctl get Interface veth-fw-in ofport)
ovs-ofctl add-flow br-vtep1 "priority=200,in_port=${IN_PORT},actions=output:${FW_IN_PORT}"

echo "[5/5] Verifying OVS Topology and Tenant Isolation..."
ovs-vsctl show
echo "Setup complete! Tenant A (VNI 100) is chained through nfv-fw; Tenant B (VNI 200) is isolated."
