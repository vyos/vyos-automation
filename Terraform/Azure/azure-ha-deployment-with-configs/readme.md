# VyOS HA on Azure with Azure Route Server, Site-to-Site IPsec and BGP

This Terraform module deploys **two VyOS instances** in a transit VNet, peered over BGP with an **Azure Route Server**, plus a data (spoke) VNet with an Ubuntu test VM. Each VyOS terminates one route-based IPsec tunnel (VTI) with BGP and BFD to your on-prem VyOS.

The Azure VyOS instances are the **passive (responder)** side; the on-prem VyOS is the **active (initiator)** side and starts both tunnels. Its public IP can therefore be **dynamic or behind NAT**.

![Infrastructure Diagram](diagram/VyOS-HA-setup-on-Azure.png)

## Why Azure Route Server?

Without Route Server, Azure only knows about on-prem networks if you create user-defined routes (UDRs) pointing at one VyOS, and you have to update them by hand (or by script) when that VyOS fails.

With Route Server:

- Each VyOS learns the on-prem prefixes over its IPsec/BGP tunnel and advertises them to Route Server over BGP.
- Route Server programs those routes into the transit VNet and, through VNet peering with `use_remote_gateways`, into the data VNet. No UDRs are needed.
- Route Server advertises the VNet address spaces (transit and data) to both VyOS instances, which pass them on to on-prem.
- If a VyOS fails, its BGP session to Route Server drops and Route Server withdraws its routes, so traffic moves to the other VyOS automatically.

Route Server only exchanges routes. Data traffic flows directly between the VMs and the VyOS instances.

### Active/standby path selection

VyOS 02 prepends its AS twice on everything it advertises, both to Route Server and to on-prem. Both directions therefore prefer VyOS 01 and fall back to VyOS 02, which keeps traffic symmetric. Remove the `AS-PREPEND` lines from `files/vyos_02_user_data.tpl` for active/active (ECMP).

Failover speed: the on-prem side uses BFD over the tunnels (sub-second). Route Server uses fixed BGP timers (60 s keepalive, 180 s hold), so if a VyOS dies without closing its BGP session, Azure can take up to 3 minutes to withdraw its routes.

## Cost

Route Server is the most expensive part of this lab and is billed per hour while it exists, whether or not traffic flows. Check the current price for your region in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/). Run `terraform destroy` when you finish testing.

Other billed resources: two VyOS VMs (plus the VyOS Marketplace software charge, if any), one Ubuntu VM, four Standard public IPs and the managed disks.

## What gets deployed

| Resource | Details |
|----------|---------|
| Transit VNet | 2 public subnets, 2 private subnets, `RouteServerSubnet` |
| Data VNet | 1 subnet with the Ubuntu test VM, peered to the transit VNet |
| VyOS 01 / VyOS 02 | `azurerm_linux_virtual_machine`, two NICs each (eth0 public, eth1 private), accelerated networking, zones 1 and 2 |
| Azure Route Server | BGP peering with both VyOS instances |
| Ubuntu 24.04 VM | Test VM in the data VNet |
| NSGs | Public: SSH from your IP, IKE/NAT-T/ESP from `ipsec_allowed_cidr`, ICMP. Private: VirtualNetwork only. Data: SSH from your IP, ICMP |

## Module structure

| File | Purpose |
|------|---------|
| `terraform.tf` | Terraform and provider version constraints, optional remote state backend |
| `providers.tf` | AzureRM provider configuration |
| `data.tf` | Read-only lookups (public IP of the machine running Terraform) |
| `locals.tf` | Computed values: names, SSH source, Route Server IPs, NSG rules, template inputs |
| `variables.tf` | All input variables, with types and validation |
| `main.tf` | Public IPs, NICs, VyOS VMs and the Ubuntu test VM |
| `network.tf` | VNets, subnets, NSG associations, VNet peering |
| `route_server.tf` | Route Server, its subnet and public IP, BGP connections |
| `security_groups.tf` | Network Security Groups and rules |
| `outputs.tf` | Public IPs, Route Server IPs, SSH commands |
| `files/vyos_01_user_data.tpl`, `files/vyos_02_user_data.tpl` | VyOS configuration applied by cloud-init on first boot |
| `files/on-prem-vyos-config.txt` | Reference configuration for the on-prem VyOS (initiator) |
| `terraform.tfvars.example` | Example variable values |

## Prerequisites

- Azure CLI installed ([installation guide](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)) and logged in:
    ```sh
    az login
    az account set --subscription "<subscription ID or name>"
    ```
- Azure subscription ID. The AzureRM provider v4 requires it. Provide it in **one** of these ways:
  - Environment variable (recommended):
    ```sh
    export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
    ```
  - Or in your `terraform.tfvars`: `subscription_id = "<your-subscription-id>"`
- An existing Resource Group in a region with availability zones (or set `vyos_zones = []`):
    ```sh
    az group create --name <resource_group> --location <location>
    ```
- VyOS Marketplace terms accepted (once per subscription):
    ```sh
    az vm image terms accept --publisher sentriumsl --offer vyos-1-2-lts-on-azure --plan vyos-1-3
    ```
- Terraform >= 1.5 ([installation guide](https://developer.hashicorp.com/terraform/install))

### Choosing the VyOS image

The module uses `sentriumsl:vyos-1-2-lts-on-azure:vyos-1-3:<version>`. Despite the legacy offer and SKU names, the `vyos-1-3` SKU contains the current VyOS 1.4.x and 1.5.x releases. List the available versions:

```sh
az vm image list --location <location> --publisher sentriumsl --offer vyos-1-2-lts-on-azure --sku vyos-1-3 --all -o table
```

Set `image_version` to the version you want. **VyOS 1.4 or later is required.**

## Usage

### 1. Set variables

```sh
cp terraform.tfvars.example terraform.tfvars
```

Required variables (Terraform prompts for any that are not set):

| Variable | Description |
|----------|-------------|
| `location` | Azure region, e.g. `westeurope` |
| `resource_group` | Name of the existing Resource Group |
| `admin_password` | Password for all VMs: 12–72 characters, 3 of lowercase, uppercase, digit, special character |
| `ipsec_psk` | IPsec pre-shared key: at least 16 characters, no single quotes. Must match the on-prem VyOS |

To avoid typing the secrets on every `plan`/`apply`, set them once per terminal session:

```sh
export TF_VAR_admin_password='...'
export TF_VAR_ipsec_psk='...'
```

Main optional variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `prefix` | `vyos-ha` | Prefix for all resource names |
| `ssh_allowed_cidr` | auto-detected | CIDR allowed to SSH. Default: your current public IP (`/32`) |
| `ipsec_allowed_cidr` | `*` | Source allowed to reach the IPsec ports |
| `on_prem_ipsec_id` | `VyOS_On-Prem` | IPsec identity of the on-prem VyOS. Must match its `local-id` |
| `vyos_bgp_as_number` / `on_prem_bgp_as_number` | `65002` / `65001` | BGP AS numbers (65515 is reserved by Route Server) |
| `vyos_vm_size` | `Standard_D2s_v5` | VyOS VM size (must support accelerated networking) |
| `vyos_zones` | `["1", "2"]` | Availability zones for VyOS 01 and 02; `[]` for regions without zones |
| `image_version` | `1.5.1` | VyOS Marketplace image version |

See `variables.tf` for the full list (address prefixes, NIC IPs, DNS, tags, etc.).

### 2. Deploy

```sh
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

Route Server takes about 15–20 minutes to create.

### 3. Configure the on-prem VyOS

Use `files/on-prem-vyos-config.txt` as a reference and replace the placeholders:

- `remote-address` of the two peers → outputs `vyos_01_public_ip` and `vyos_02_public_ip`
- PSK secret → the same value as `ipsec_psk`
- `local-id` → the same value as `on_prem_ipsec_id`
- LAN prefix, DNS and AS numbers → your on-prem values

The IKE and ESP proposals (AES-256, SHA-256, DH group 19) **must be identical on both sides**.

| | Azure VyOS 01 / 02 (passive) | On-prem VyOS (active) |
|---|---|---|
| `connection-type` | `none` | `initiate` |
| `remote-address` | `any` | Azure VyOS public IPs |
| `local-address` | private IP of the public NIC | `any` |
| DPD action | `clear` | `restart` |
| `close-action` | `none` | `start` |
| VTI | `10.2.100.11/32` / `10.2.100.12/32` | `10.1.100.11/32` (vti1) / `10.1.100.12/32` (vti2) |

### 4. Verify

On the Azure VyOS instances:

```sh
show vpn ipsec sa          # tunnel to on-prem "up"
show ip bgp summary        # on-prem neighbor and both Route Server IPs "Established"
show ip route bgp          # on-prem prefixes and VNet prefixes
```

On-prem: `show ip bgp` should list the transit and data VNet prefixes with VyOS 01 as best path.

In Azure: check the effective routes of the Ubuntu VM NIC; the on-prem prefixes should point to the VyOS 01 private IP:

```sh
az network nic show-effective-route-table -g <resource_group> -n vyos-ha-ubuntu-nic -o table
az network routeserver peering list-learned-routes -g <resource_group> --routeserver vyos-ha-route-server -n rs-bgp-vyos-01
```

Then ping the Ubuntu VM private IP (output `ubuntu_vm_private_ip`) from the on-prem LAN.

### 5. Test failover

Stop VyOS 01 (`az vm stop` or `sudo poweroff`) and repeat the checks: traffic should move to VyOS 02. Start VyOS 01 again; traffic returns to it.

### 6. Destroy

```sh
terraform destroy
```

## Management

```sh
terraform output
```

- `ssh_command_vyos_01`, `ssh_command_vyos_02`, `ssh_command_ubuntu_vm` – ready-to-use SSH commands (password login)
- `vyos_01_public_ip`, `vyos_02_public_ip` – IPsec peers for the on-prem VyOS
- `route_server_ips`, `route_server_asn` – Route Server BGP peers

## Important notes

- **Your public IP changed?** Run `terraform apply` again to update the SSH rules. Behind a corporate proxy, VPN or NAT pool, the detected IP may differ from your SSH source; set `ssh_allowed_cidr` to your egress range instead.
- **Do not change the NSGs in the Azure Portal.** The next `terraform apply` will overwrite manual changes.
- **Changing a `.tpl` file recreates that VyOS VM.** The configuration is applied by cloud-init only on first boot.
- **Template syntax rules for `vyos_config_commands`:**
  - Leaf values go in single quotes: `remote-address 'any'`, `close-action 'none'`.
  - Tag node keys are part of the path and stay unquoted: `network 192.168.11.0/24`, `neighbor 192.168.3.4`, `static route 192.168.3.0/27 next-hop 192.168.11.1`.
  - Valueless commands have no quotes: `ikev2-reauth`, `disable-connected-check`.
  - Never put `: ` (colon followed by a space) in a description; YAML then reads the line as a key/value pair and cloud-init skips it.
- **Route Server peering requirements:** VyOS reaches Route Server through a static route via the private subnet gateway and uses `ebgp-multihop`, because Route Server lives in its own subnet. Both are in the templates.
- **Secrets:** `/var/log/cloud-init.log` and `/var/lib/cloud/instance/user-data.txt` on the VyOS contain the PSK in clear text. Use `show configuration commands | strip-private` when sharing configuration output.

## Troubleshooting

| Symptom | Where to look |
|---------|---------------|
| Part of the configuration is missing | `sudo grep -n "Unable to configure" /var/log/cloud-init.log` |
| `configure` warns about a config error on boot | `configure` → `load` → `compare commands` → `commit` shows the exact error |
| BGP to Route Server stays `Active` | `show ip route 192.168.3.0/27` must point to eth1; check the private NSG; `ping` the Route Server IPs from VyOS |
| VM not reachable over SSH | Azure Portal → VM → Help → **Serial console** / **Boot diagnostics** |
| Tunnel does not come up | Proposals, PSK and IDs must match on both sides; NSG must allow UDP 500/4500 from the on-prem public IP |

For further assistance, refer to the [VyOS documentation](https://docs.vyos.io/), the [Azure Route Server documentation](https://learn.microsoft.com/azure/route-server/) and the [Terraform AzureRM provider documentation](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs).
