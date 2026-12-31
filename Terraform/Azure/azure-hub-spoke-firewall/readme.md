# VyOS hub-and-spoke firewall on Azure (active/active with Azure Load Balancer)

This module deploys **two stand-alone VyOS firewalls** in a hub VNet, behind Azure load balancers, as the central firewall for:

- **a spoke VNet** (internal Azure workloads), connected with VNet peering
- **a DMZ** (published web server), reachable from the internet on TCP 80/443
- **an on-prem site**, connected with IPsec + BGP (the on-prem VyOS initiates, so its public IP can be dynamic)

There is no VRRP, conntrack sync or Route Server: high availability comes from the Azure load balancers' health probes. Both VyOS instances are active.

## Architecture

```
                          Internet
                             │
              ┌──────────────┴──────────────┐
              │ Public LB (TCP 80/443)       │  VyOS public IPs (outbound SNAT + IPsec)
              └──────────────┬──────────────┘
   Hub VNet 10.100.0.0/16    │ untrust 10.100.0.0/24
        ┌────────────────────┴────────────────────┐
        │ eth0                                eth0│
   ┌────┴─────┐                              ┌────┴─────┐
   │ VyOS-01  │  ← IPsec + BGP → on-prem →   │ VyOS-02  │
   │ zone 1   │                              │ zone 2   │
   └┬───────┬─┘                              └─┬───────┬┘
eth1│       │eth2                          eth2│       │eth1
    │  trust 10.100.1.0/24   dmz-nva 10.100.2.0/24     │
    │  ILB trust .10         ILB dmz .10                │
    │                             │
    │ peering                     │ dmz-workload 10.100.3.0/24
    │                             └── web server 10.100.3.10 (nginx)
 Spoke VNet 10.101.0.0/16
   workload 10.101.1.0/24 ── test VM
```

## How the Azure load balancers fit in

Azure Load Balancer is not a box in the data path that you route *to* in the traditional sense. It is a function of the Azure network fabric (SDN): the hosts running your VMs apply the load-balancing decision.

**Internal load balancer (ILB) as a next hop.** The spoke and DMZ subnets have route tables (UDRs) whose next hop is the ILB frontend IP (`10.100.1.10` / `10.100.2.10`). When a spoke VM sends a packet to the internet, the fabric sees the UDR, picks a healthy backend (VyOS-01 or VyOS-02) by hashing the flow (source/destination IP and port, protocol), and delivers the packet to that VyOS NIC **without changing the destination address**. That's why the VyOS NIC needs IP forwarding enabled. The **HA ports** rule (protocol All, port 0) means every protocol and port is forwarded.

**Frontend IP.** The ILB frontend is a private IP taken from a subnet (`trust`, `dmz-nva`). Nothing answers ARP or ping on it; it exists only as a target for routes and rules.

**Backend pool.** A list of VM NIC IP configurations (here: the VyOS eth1 NICs for the trust ILB, eth2 for the DMZ ILB, eth0 for the public LB). Each NIC belongs to only one of these load balancers.

**Health probes.** Every 5 seconds the fabric opens a TCP connection to port 22 on each backend NIC, always from the special Azure address `168.63.129.16`. A backend that stops answering stops receiving new flows. The probe reply must leave the **same NIC** it arrived on, so the VyOS template uses `policy local-route` to send replies from eth1/eth2 back through their own subnet gateway.

**Public load balancer.** Its frontend is a public IP. For TCP 80/443 it translates the destination to the chosen VyOS eth0 private IP (source = the client's IP). VyOS then DNATs to the DMZ web server and SNATs to its own DMZ IP, so the reply returns through the same VyOS.

**Flow symmetry.** A stateful firewall must see both directions of a connection. This design keeps flows symmetric with NAT:

| Flow | Path | Why it stays on one VyOS |
|------|------|--------------------------|
| Spoke/DMZ → internet | UDR → ILB → VyOS-X → SNAT to VyOS-X public IP | Replies come back to VyOS-X's public IP |
| Internet → DMZ web | Public LB → VyOS-X → DNAT + SNAT to VyOS-X DMZ IP | Server replies to VyOS-X |
| Spoke → DMZ | UDR → ILB → VyOS-X → SNAT to VyOS-X DMZ IP | Server replies to VyOS-X |
| Spoke ↔ on-prem | On-prem picks a tunnel; replies may use the other VyOS | Both sides are in the INTERNAL zone, where intra-zone traffic is accepted, so asymmetry is harmless |

## Zones and policy

| From \ To | INTERNET (eth0) | INTERNAL (eth1 spokes + vti1 on-prem) | DMZ (eth2) | LOCAL (VyOS) |
|---|---|---|---|---|
| **INTERNET** | — | replies only | TCP 80/443 to the web server | IKE, NAT-T, ESP, SSH from your IP, LB probe |
| **INTERNAL** | TCP 80/443 | accept (intra-zone) | TCP 22/80/443, ICMP | SSH, BGP, ICMP, LB probe |
| **DMZ** | TCP 80/443 | replies only | — | LB probe, ICMP |
| **LOCAL** | accept | accept | accept | — |

Default action everywhere else: **drop**. NAT: masquerade on eth0 for the spoke and DMZ prefixes, masquerade on eth2 for traffic entering the DMZ, DNAT TCP 80/443 on eth0 to the web server.

## Cost

Main items: two VyOS VMs (`Standard_DS3_v2` by default, plus any VyOS Marketplace software charge), three Standard load balancers (billed per rule-hour plus per GB processed; far cheaper than Azure Route Server), two test VMs, three public IPs. Run `terraform destroy` when you finish testing.

## Module structure

| File | Purpose |
|------|---------|
| `terraform.tf`, `providers.tf` | Version constraints, provider, optional backend |
| `data.tf` | Detects your public IP for the SSH rule |
| `locals.tf` | VyOS node map, fixed addresses, NSG rule maps |
| `variables.tf` | Inputs with types and validation |
| `network.tf` | Hub and spoke VNets, subnets, peering, route tables |
| `load_balancers.tf` | Public LB, trust ILB, DMZ ILB, probes, rules, backend pools |
| `security_groups.tf` | NSGs (outer layer; VyOS is the policy point) |
| `main.tf` | VyOS public IPs, NICs and VMs |
| `test_vms.tf` | Optional spoke test VM and DMZ nginx server |
| `outputs.tf` | Public IPs, web URL, SSH commands |
| `files/vyos_user_data.tpl` | VyOS configuration (cloud-init, first boot) |
| `files/on-prem-vyos-config.txt` | Reference configuration for the on-prem VyOS |
| `files/dmz_web_cloud_init.yaml` | nginx installation for the DMZ test server |

## Prerequisites

- Azure CLI logged in, and `export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)` (or set `subscription_id`)
- An existing Resource Group in a region with availability zones (or `vyos_zones = []`)
- VyOS Marketplace terms accepted once: `az vm image terms accept --publisher sentriumsl --offer vyos-1-2-lts-on-azure --plan vyos-1-3`
- **VM quota:** each VyOS needs a size with **3 NICs** and accelerated networking. `Standard_DS3_v2` uses 4 vCPUs from the DSv2 family (8 for both). Check with `az vm list-usage --location <location> -o table`.
- VyOS **1.5** image (the firewall syntax requires it). List versions: `az vm image list --location <location> --publisher sentriumsl --offer vyos-1-2-lts-on-azure --sku vyos-1-3 --all -o table`

## Usage

```sh
cp terraform.tfvars.example terraform.tfvars    # set location, resource_group, on_prem_prefixes
export TF_VAR_admin_password='...'
export TF_VAR_ipsec_psk='...'
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Then configure the on-prem VyOS from `files/on-prem-vyos-config.txt`, using the `vyos_public_ips` output and the same PSK.

## Verify

| Check | Command / action | Expected |
|---|---|---|
| Config applied | VyOS: `configure` | No "config error on boot" warning |
| Zones | VyOS: `show configuration commands \| match "firewall zone"` | INTERNET, INTERNAL, DMZ, LOCAL zones present |
| LB health | Portal → each load balancer → Insights / Metrics → Health probe status | Both VyOS healthy |
| Spoke internet | `terraform output ssh_commands` → spoke VM: `curl -I https://www.vyos.io` | Works; `ping 8.8.8.8` fails (only 80/443 allowed) |
| Published web | Browser: `terraform output web_url` | DMZ page |
| Spoke → DMZ | Spoke VM: `curl http://10.100.3.10` | DMZ page |
| DMZ → spoke | DMZ VM: `ping <spoke VM IP>` | Fails (blocked) |
| IPsec / BGP | VyOS: `show vpn ipsec sa`, `show ip bgp summary` | Tunnel up, on-prem neighbor Established |
| On-prem ↔ spoke | On-prem LAN: `ping <spoke VM IP>` | Works |
| Failover | `az vm stop -g <rg> -n vyos-hub-vyos-01`, repeat the spoke `curl` | Works through VyOS-02 after the probes mark VyOS-01 down |

## Important notes and limitations

- **Tunnel failure with a healthy VyOS:** the load balancer probes only check that VyOS is alive (TCP 22), not that its IPsec tunnel is up. If one VyOS loses its tunnel but stays healthy, spoke → on-prem flows hashed to that VyOS are dropped until the tunnel recovers. Internet and DMZ traffic are not affected. For fully dynamic on-prem failover, see the Route Server design in `azure-ha-deployment-with-configs`.
- **Both VyOS public IPs also publish the web server** on 80/443 (same DNAT rule). Use the public load balancer IP for clients.
- **Test VMs have no public IP** (a public IP plus a 0.0.0.0/0 UDR would break return traffic). Reach them with `ssh -J` through VyOS, as in the `ssh_commands` output.
- **Template syntax:** leaf values in single quotes; tag node keys (route prefix, next-hop, neighbor IP, network prefix) unquoted; no `: ` in descriptions.
- **Changing the template recreates the VyOS VMs** (cloud-init runs only on first boot).
- **Secrets:** `/var/log/cloud-init.log` on VyOS contains the PSK. Use `show configuration commands | strip-private` when sharing output.
