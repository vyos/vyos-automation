# VyOS instance (NVA) on Azure with Site-to-Site IPsec VPN, BGP, NAT and DNS forwarding

This Terraform module deploys a VyOS instance (NVA) on Azure from the Azure Marketplace image and configures it automatically on first boot (cloud-init). The Azure VyOS acts as the **passive (responder)** side of a route-based IPsec tunnel (VTI) with BGP; your on-prem VyOS is the **active (initiator)** side. Because the on-prem router always starts the tunnel, its public IP address can be **dynamic or behind NAT** – only the Azure side needs a static public IP.

![Infrastructure Diagram](diagram/VyOS-instance-on-Azure.png)

## What gets deployed

- Virtual Network with a public and a private subnet
- Static Standard public IP for the VyOS instance
- VyOS VM with two NICs: `eth0` (public) and `eth1` (private), IP forwarding enabled
- Route table on the private subnet with a default route via the VyOS private NIC
- Network Security Group on the VyOS public NIC:
  - SSH only from your public IP (auto-detected) or from `ssh_allowed_cidr`
  - IKE (UDP 500), NAT-T (UDP 4500) and ESP from `ipsec_allowed_cidr`
- VyOS configuration: interfaces, DNS forwarding, source NAT, IPsec (IKEv2, VTI) and BGP

## Module structure

| File | Purpose |
|------|---------|
| `terraform.tf` | Terraform and provider version constraints, optional remote state backend |
| `providers.tf` | AzureRM provider configuration |
| `data.tf` | Read-only lookups (public IP of the machine running Terraform) |
| `locals.tf` | Computed values: naming, SSH source, NSG rules |
| `variables.tf` | All input variables, with types and validation |
| `main.tf` | VyOS virtual machine |
| `virtual_networks.tf` | VNet, subnets, public IP, NICs, route table |
| `security_groups.tf` | Network Security Group and inbound rules |
| `outputs.tf` | Management information (public IP, SSH command, etc.) |
| `files/vyos_01_user_data.tpl` | VyOS configuration applied by cloud-init on first boot |
| `files/on_prem_vyos_instance.conf` | Reference configuration for the on-prem VyOS (initiator) |
| `terraform.tfvars.example` | Example variable values |

## Prerequisites

- Azure CLI installed ([installation guide](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)) and logged in:
    ```sh
    az login
    az account set --subscription "<subscription ID or name>"
    ```
- Subscription ID exported for the AzureRM provider (v4 requires it), unless you set `subscription_id` in `terraform.tfvars`:
    ```sh
    export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
    ```
- An existing Resource Group:
    ```sh
    az group create --name <resource_group> --location <location>
    ```
- VyOS Marketplace terms accepted (once per subscription):
    ```sh
    az vm image terms accept --publisher sentriumsl --offer vyos-1-2-lts-on-azure --plan vyos-1-3
    ```
- Terraform >= 1.5 installed ([installation guide](https://developer.hashicorp.com/terraform/install))

## Usage

### 1. Set variables

Copy the example file and adjust it:

```sh
cp terraform.tfvars.example terraform.tfvars
```

Required variables (Terraform prompts for any that are not set):

| Variable | Description |
|----------|-------------|
| `location` | Azure region, e.g. `westeurope` |
| `resource_group` | Name of the existing Resource Group |
| `admin_password` | VyOS admin password: 12–72 characters, 3 of lowercase, uppercase, digit, special character |
| `ipsec_psk` | IPsec pre-shared key: at least 16 characters, no single quotes. Must match the on-prem VyOS |

To avoid typing the secrets on every `plan`/`apply`, export them once per shell:

```sh
export TF_VAR_admin_password='...'
export TF_VAR_ipsec_psk='...'
terraform plan -out=tfplan
```

Optional variables:

| Variable | Default | Description |
|----------|---------|-------------|
| `ssh_allowed_cidr` | auto-detected | CIDR allowed to SSH into VyOS. Default: your current public IP (`/32`) |
| `ipsec_allowed_cidr` | `*` | Source allowed to reach the IPsec ports. Restrict it if you know your on-prem ISP range |
| `on_prem_ipsec_id` | `onprem-vyos` | IPsec identity of the on-prem VyOS. Must match its `local-id` |
| `vnet_01_bgp_as_number` / `on_prem_bgp_as_number` | `65001` / `65002` | BGP AS numbers |
| `vm_size` | `Standard_B2s` | VM size. Use a size with accelerated networking (e.g. `Standard_D2s_v5`) for performance tests |
| `image_version` | see `variables.tf` | VyOS Marketplace image version |

See `variables.tf` for the full list (network prefixes, DNS servers, tags, etc.).

### 2. Deploy

```sh
terraform init
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

### 3. Configure the on-prem VyOS

Use `files/on_prem_vyos_instance.conf` as a reference and replace the placeholders:

- `<Azure_VyOS_Instance_Public_IP_Address>` → output `VyOS_01_Public_IP_Address`
- PSK secret → the same value as `ipsec_psk`
- `local-id` → the same value as `on_prem_ipsec_id`
- LAN prefix, DNS servers and AS numbers → your on-prem values

The IKE and ESP proposals (AES-256, SHA-256, DH group 19) **must be identical on both sides**.

| | Azure VyOS (passive) | On-prem VyOS (active) |
|---|---|---|
| `connection-type` | `none` | `initiate` |
| `remote-address` | `any` | Azure public IP |
| `local-address` | private IP of the public NIC | `any` |
| DPD action | `clear` | `restart` |
| `close-action` | `none` | `start` |
| VTI address | `10.1.100.10/30` | `10.1.100.9/30` |

### 4. Verify

On both routers:

```sh
show vpn ipsec sa          # tunnel should be "up"
show ip bgp summary        # neighbor should be "Established"
show ip route bgp          # routes learned from the other side
```

### 5. Destroy

```sh
terraform destroy
```

## Management

```sh
terraform output
```

- `ssh_command` – ready-to-use SSH command
- `VyOS_01_Public_IP_Address` – public IP of the Azure VyOS (the on-prem IPsec peer)
- `ssh_allowed_from` – source CIDR currently allowed to SSH

## Important notes

- **Your public IP changed?** Run `terraform apply` again to update the SSH rule. If you are behind a corporate proxy, VPN or NAT pool, the auto-detected IP may differ from your SSH source address; set `ssh_allowed_cidr` to your egress range instead.
- **Do not change the NSG in the Azure Portal.** The next `terraform apply` will overwrite manual changes.
- **Changing `files/vyos_01_user_data.tpl` recreates the VM.** The configuration is applied by cloud-init only on first boot, so any change to the template replaces the VM on the next `terraform apply`. The public IP and network resources are kept.
- **Template syntax:** every value in `vyos_config_commands` must be in single quotes (e.g. `remote-address 'any'`). Unquoted values are not recognized by the VyOS cloud-init module and can break the configuration on boot. Commands without a value (e.g. `ikev2-reauth`, `disable-connected-check`) have no quotes.
- **Secrets:** `/var/log/cloud-init.log` and `/var/lib/cloud/instance/user-data.txt` on the VyOS contain the PSK in clear text. Use `show configuration commands | strip-private` when sharing configuration output.

## Troubleshooting

| Symptom | Where to look |
|---------|---------------|
| Part of the configuration is missing | `sudo grep -n "Unable to configure" /var/log/cloud-init.log` |
| `configure` warns about a config error on boot | `configure` → `load` → `compare commands` → `commit` shows the exact error |
| VM not reachable over SSH | Azure Portal → VM → Help → **Serial console** / **Boot diagnostics** |
| Tunnel does not come up | Check that proposals, PSK and IDs match on both sides; check NSG allows UDP 500/4500 from the on-prem public IP |

For further assistance, refer to the [VyOS documentation](https://docs.vyos.io/), the [Terraform AzureRM provider documentation](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs) and the [Azure documentation](https://learn.microsoft.com/en-us/azure/).
