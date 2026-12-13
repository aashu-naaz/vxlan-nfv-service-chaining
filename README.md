# vxlan-nfv-service-chaining
Multi-tenant VXLAN overlay network using Open vSwitch (OVS) with VNI tenant isolation and Linux iptables NFV firewall service chaining
# Multi-Tenant VXLAN Overlay with NFV Service Chaining

A reproducible Software-Defined Networking (SDN) lab implementing a multi-tenant **VXLAN overlay network** using **Open vSwitch (OVS)**, strict tenant isolation across separate Virtual Network Identifiers (**VNIs**), and **NFV service chaining** through a virtualized Linux `iptables` firewall.

---

## Architecture & Traffic Flow Diagram

```text
+-----------------------------------+               +-----------------------------------+
|           VTEP-1 (br-vtep1)       |               |           VTEP-2 (br-vtep2)       |
|         Underlay: 192.168.100.1   |               |         Underlay: 192.168.100.2   |
|                                   |               |                                   |
|  [Tenant A - H1]                  |               |                  [Tenant A - H2]  |
|   10.10.10.11/24                  |               |                   10.10.10.12/24  |
|         |                         |               |                         ^         |
|         v (OpenFlow Steer)        |   VNI 100     |                         |         |
|  +--------------+                 |  VXLAN Tunnel |                         |         |
|  | NFV Firewall |================>|===============|========================>+         |
|  |  (iptables)  |                 |               |                                   |
|  +--------------+                 |               |                                   |
|                                   |               |                                   |
|  [Tenant B - H1]                  |   VNI 200     |                  [Tenant B - H2]  |
|   10.10.20.11/24  ================|===============|================>  10.10.20.12/24  |
+-----------------------------------+  VXLAN Tunnel +-----------------------------------+
