#!/usr/bin/env bash
# Verification script for VXLAN Tenant Isolation & NFV Service Chaining

echo "=== 1. Tenant A Intra-Tenant Connectivity Across VTEPs (Through NFV Firewall) ==="
ip netns exec tenantA-h1 ping -c 3 10.10.10.12

echo "=== 2. Tenant B Intra-Tenant Connectivity Across VTEPs (VNI 200) ==="
ip netns exec tenantB-h1 ping -c 3 10.10.20.12

echo "=== 3. Cross-Tenant Isolation Test (Tenant A -> Tenant B MUST FAIL) ==="
if ip netns exec tenantA-h1 ping -c 2 -W 1 10.10.20.11; then
    echo "ERROR: Cross-tenant leak detected!"
else
    echo "PASS: Tenant A and Tenant B are strictly isolated across VXLAN VNIs."
fi

echo "=== 4. NFV Firewall Packet Counters (Proving Service Chaining Path) ==="
ip netns exec nfv-fw iptables -L FORWARD -v -n
