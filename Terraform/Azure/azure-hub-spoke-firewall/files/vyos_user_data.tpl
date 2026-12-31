#cloud-config
# VyOS hub firewall on Azure (stand-alone, active/active behind Azure load balancers).
# Quoting rule: leaf values in single quotes; tag node keys (route prefix, next-hop,
# neighbor IP, network prefix, rule number, zone name) unquoted. No ": " in descriptions.
vyos_config_commands:
    # ---------------- System and interfaces
    - set system host-name '${hostname}'
    - set system login banner pre-login 'VyOS hub firewall on Azure'
    - set interfaces ethernet eth0 description 'UNTRUST - internet'
    - set interfaces ethernet eth1 description 'TRUST - spokes'
    - delete interfaces ethernet eth1 address
    - set interfaces ethernet eth1 address '${trust_ip}/${trust_len}'
    - set interfaces ethernet eth2 description 'DMZ'
    - delete interfaces ethernet eth2 address
    - set interfaces ethernet eth2 address '${dmz_ip}/${dmz_len}'
    - set interfaces vti vti1 address '${vti_local}/32'
    - set interfaces vti vti1 description 'Tunnel to on-prem VyOS'
    - set interfaces vti vti1 ip adjust-mss '1350'

    # ---------------- Routing
    # Default route comes from DHCP on eth0. Azure networks are reached via each subnet gateway (.1).
    - set protocols static route ${spoke_prefix} next-hop ${trust_gw}
    - set protocols static route ${dmz_workload_prefix} next-hop ${dmz_gw}
    - set protocols static route ${vti_peer}/32 interface vti1
    # Load balancer health probes come from 168.63.129.16 on every NIC; reply out of the same NIC.
    - set policy local-route rule 10 source address '${trust_ip}'
    - set policy local-route rule 10 set table '11'
    - set protocols static table 11 route 168.63.129.16/32 next-hop ${trust_gw}
    - set policy local-route rule 20 source address '${dmz_ip}'
    - set policy local-route rule 20 set table '12'
    - set protocols static table 12 route 168.63.129.16/32 next-hop ${dmz_gw}

    # ---------------- Groups
    - set firewall group network-group AZURE-INTERNAL network '${spoke_prefix}'
    - set firewall group network-group AZURE-INTERNAL network '${dmz_workload_prefix}'
    - set firewall group port-group WEB port '80'
    - set firewall group port-group WEB port '443'

    # ---------------- NAT
    # Outbound internet for spokes and DMZ (masquerade to this VyOS; Azure maps it to the VyOS public IP)
    - set nat source rule 100 description 'Azure internal to internet'
    - set nat source rule 100 outbound-interface name 'eth0'
    - set nat source rule 100 source group network-group 'AZURE-INTERNAL'
    - set nat source rule 100 translation address 'masquerade'
    # Everything entering the DMZ is source-NATed to this VyOS, so replies come back to the same firewall
    - set nat source rule 200 description 'Return symmetry for DMZ'
    - set nat source rule 200 outbound-interface name 'eth2'
    - set nat source rule 200 translation address 'masquerade'
    # Published web server (public load balancer -> eth0 -> DMZ)
    - set nat destination rule 10 description 'Publish DMZ web server'
    - set nat destination rule 10 inbound-interface name 'eth0'
    - set nat destination rule 10 protocol 'tcp'
    - set nat destination rule 10 destination group port-group 'WEB'
    - set nat destination rule 10 translation address '${dmz_server_ip}'

    # ---------------- Firewall rule sets
    # INTERNET -> LOCAL (the router itself)
    - set firewall ipv4 name INET-TO-LOCAL default-action 'drop'
    - set firewall ipv4 name INET-TO-LOCAL rule 1 action 'accept'
    - set firewall ipv4 name INET-TO-LOCAL rule 1 state 'established'
    - set firewall ipv4 name INET-TO-LOCAL rule 1 state 'related'
    - set firewall ipv4 name INET-TO-LOCAL rule 2 action 'drop'
    - set firewall ipv4 name INET-TO-LOCAL rule 2 state 'invalid'
    - set firewall ipv4 name INET-TO-LOCAL rule 10 description 'IKE and NAT-T'
    - set firewall ipv4 name INET-TO-LOCAL rule 10 action 'accept'
    - set firewall ipv4 name INET-TO-LOCAL rule 10 protocol 'udp'
    - set firewall ipv4 name INET-TO-LOCAL rule 10 destination port '500,4500'
    - set firewall ipv4 name INET-TO-LOCAL rule 11 description 'ESP'
    - set firewall ipv4 name INET-TO-LOCAL rule 11 action 'accept'
    - set firewall ipv4 name INET-TO-LOCAL rule 11 protocol 'esp'
    - set firewall ipv4 name INET-TO-LOCAL rule 20 description 'SSH from management'
    - set firewall ipv4 name INET-TO-LOCAL rule 20 action 'accept'
    - set firewall ipv4 name INET-TO-LOCAL rule 20 protocol 'tcp'
    - set firewall ipv4 name INET-TO-LOCAL rule 20 destination port '22'
    - set firewall ipv4 name INET-TO-LOCAL rule 20 source address '${ssh_source_cidr}'
    - set firewall ipv4 name INET-TO-LOCAL rule 30 description 'Azure load balancer probe'
    - set firewall ipv4 name INET-TO-LOCAL rule 30 action 'accept'
    - set firewall ipv4 name INET-TO-LOCAL rule 30 protocol 'tcp'
    - set firewall ipv4 name INET-TO-LOCAL rule 30 destination port '22'
    - set firewall ipv4 name INET-TO-LOCAL rule 30 source address '168.63.129.16'
    # INTERNAL -> LOCAL
    - set firewall ipv4 name INT-TO-LOCAL default-action 'drop'
    - set firewall ipv4 name INT-TO-LOCAL rule 1 action 'accept'
    - set firewall ipv4 name INT-TO-LOCAL rule 1 state 'established'
    - set firewall ipv4 name INT-TO-LOCAL rule 1 state 'related'
    - set firewall ipv4 name INT-TO-LOCAL rule 2 action 'drop'
    - set firewall ipv4 name INT-TO-LOCAL rule 2 state 'invalid'
    - set firewall ipv4 name INT-TO-LOCAL rule 10 description 'SSH, BGP and LB probe'
    - set firewall ipv4 name INT-TO-LOCAL rule 10 action 'accept'
    - set firewall ipv4 name INT-TO-LOCAL rule 10 protocol 'tcp'
    - set firewall ipv4 name INT-TO-LOCAL rule 10 destination port '22,179'
    - set firewall ipv4 name INT-TO-LOCAL rule 11 action 'accept'
    - set firewall ipv4 name INT-TO-LOCAL rule 11 protocol 'icmp'
    # DMZ -> LOCAL
    - set firewall ipv4 name DMZ-TO-LOCAL default-action 'drop'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 1 action 'accept'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 1 state 'established'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 1 state 'related'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 2 action 'drop'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 2 state 'invalid'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 10 description 'Azure load balancer probe'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 10 action 'accept'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 10 protocol 'tcp'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 10 destination port '22'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 10 source address '168.63.129.16'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 11 action 'accept'
    - set firewall ipv4 name DMZ-TO-LOCAL rule 11 protocol 'icmp'
    # INTERNAL -> INTERNET (web only)
    - set firewall ipv4 name INT-TO-INET default-action 'drop'
    - set firewall ipv4 name INT-TO-INET rule 1 action 'accept'
    - set firewall ipv4 name INT-TO-INET rule 1 state 'established'
    - set firewall ipv4 name INT-TO-INET rule 1 state 'related'
    - set firewall ipv4 name INT-TO-INET rule 2 action 'drop'
    - set firewall ipv4 name INT-TO-INET rule 2 state 'invalid'
    - set firewall ipv4 name INT-TO-INET rule 10 description 'HTTP and HTTPS'
    - set firewall ipv4 name INT-TO-INET rule 10 action 'accept'
    - set firewall ipv4 name INT-TO-INET rule 10 protocol 'tcp'
    - set firewall ipv4 name INT-TO-INET rule 10 destination group port-group 'WEB'
    # DMZ -> INTERNET (web only, for updates)
    - set firewall ipv4 name DMZ-TO-INET default-action 'drop'
    - set firewall ipv4 name DMZ-TO-INET rule 1 action 'accept'
    - set firewall ipv4 name DMZ-TO-INET rule 1 state 'established'
    - set firewall ipv4 name DMZ-TO-INET rule 1 state 'related'
    - set firewall ipv4 name DMZ-TO-INET rule 2 action 'drop'
    - set firewall ipv4 name DMZ-TO-INET rule 2 state 'invalid'
    - set firewall ipv4 name DMZ-TO-INET rule 10 description 'HTTP and HTTPS'
    - set firewall ipv4 name DMZ-TO-INET rule 10 action 'accept'
    - set firewall ipv4 name DMZ-TO-INET rule 10 protocol 'tcp'
    - set firewall ipv4 name DMZ-TO-INET rule 10 destination group port-group 'WEB'
    # INTERNET -> DMZ (published web server only)
    - set firewall ipv4 name INET-TO-DMZ default-action 'drop'
    - set firewall ipv4 name INET-TO-DMZ rule 1 action 'accept'
    - set firewall ipv4 name INET-TO-DMZ rule 1 state 'established'
    - set firewall ipv4 name INET-TO-DMZ rule 1 state 'related'
    - set firewall ipv4 name INET-TO-DMZ rule 2 action 'drop'
    - set firewall ipv4 name INET-TO-DMZ rule 2 state 'invalid'
    - set firewall ipv4 name INET-TO-DMZ rule 10 description 'Published web server'
    - set firewall ipv4 name INET-TO-DMZ rule 10 action 'accept'
    - set firewall ipv4 name INET-TO-DMZ rule 10 protocol 'tcp'
    - set firewall ipv4 name INET-TO-DMZ rule 10 destination address '${dmz_server_ip}'
    - set firewall ipv4 name INET-TO-DMZ rule 10 destination group port-group 'WEB'
    # INTERNAL -> DMZ (management and web)
    - set firewall ipv4 name INT-TO-DMZ default-action 'drop'
    - set firewall ipv4 name INT-TO-DMZ rule 1 action 'accept'
    - set firewall ipv4 name INT-TO-DMZ rule 1 state 'established'
    - set firewall ipv4 name INT-TO-DMZ rule 1 state 'related'
    - set firewall ipv4 name INT-TO-DMZ rule 2 action 'drop'
    - set firewall ipv4 name INT-TO-DMZ rule 2 state 'invalid'
    - set firewall ipv4 name INT-TO-DMZ rule 10 description 'SSH, HTTP and HTTPS'
    - set firewall ipv4 name INT-TO-DMZ rule 10 action 'accept'
    - set firewall ipv4 name INT-TO-DMZ rule 10 protocol 'tcp'
    - set firewall ipv4 name INT-TO-DMZ rule 10 destination port '22,80,443'
    - set firewall ipv4 name INT-TO-DMZ rule 11 action 'accept'
    - set firewall ipv4 name INT-TO-DMZ rule 11 protocol 'icmp'
    # INTERNET -> INTERNAL and DMZ -> INTERNAL (replies only)
    - set firewall ipv4 name INET-TO-INT default-action 'drop'
    - set firewall ipv4 name INET-TO-INT rule 1 action 'accept'
    - set firewall ipv4 name INET-TO-INT rule 1 state 'established'
    - set firewall ipv4 name INET-TO-INT rule 1 state 'related'
    - set firewall ipv4 name DMZ-TO-INT default-action 'drop'
    - set firewall ipv4 name DMZ-TO-INT rule 1 action 'accept'
    - set firewall ipv4 name DMZ-TO-INT rule 1 state 'established'
    - set firewall ipv4 name DMZ-TO-INT rule 1 state 'related'
    # LOCAL -> any (traffic originated by the router)
    - set firewall ipv4 name LOCAL-OUT default-action 'accept'

    # ---------------- Zones
    - set firewall zone LOCAL local-zone
    - set firewall zone LOCAL default-action 'drop'
    - set firewall zone LOCAL from INTERNET firewall name 'INET-TO-LOCAL'
    - set firewall zone LOCAL from INTERNAL firewall name 'INT-TO-LOCAL'
    - set firewall zone LOCAL from DMZ firewall name 'DMZ-TO-LOCAL'
    - set firewall zone INTERNET description 'Internet (untrust)'
    - set firewall zone INTERNET interface 'eth0'
    - set firewall zone INTERNET default-action 'drop'
    - set firewall zone INTERNET from INTERNAL firewall name 'INT-TO-INET'
    - set firewall zone INTERNET from DMZ firewall name 'DMZ-TO-INET'
    - set firewall zone INTERNET from LOCAL firewall name 'LOCAL-OUT'
    # Azure spokes (eth1) and on-prem (vti1) share the INTERNAL zone.
    # Intra-zone traffic is accepted, which also tolerates asymmetric paths
    # between the two active firewalls.
    - set firewall zone INTERNAL description 'Azure spokes and on-prem'
    - set firewall zone INTERNAL interface 'eth1'
    - set firewall zone INTERNAL interface 'vti1'
    - set firewall zone INTERNAL default-action 'drop'
    - set firewall zone INTERNAL intra-zone-filtering action 'accept'
    - set firewall zone INTERNAL from INTERNET firewall name 'INET-TO-INT'
    - set firewall zone INTERNAL from DMZ firewall name 'DMZ-TO-INT'
    - set firewall zone INTERNAL from LOCAL firewall name 'LOCAL-OUT'
    - set firewall zone DMZ description 'Published servers'
    - set firewall zone DMZ interface 'eth2'
    - set firewall zone DMZ default-action 'drop'
    - set firewall zone DMZ from INTERNET firewall name 'INET-TO-DMZ'
    - set firewall zone DMZ from INTERNAL firewall name 'INT-TO-DMZ'
    - set firewall zone DMZ from LOCAL firewall name 'LOCAL-OUT'

    # ---------------- IPsec to on-prem (passive; the on-prem VyOS initiates)
    - set vpn ipsec interface 'eth0'
    - set vpn ipsec options disable-route-autoinstall
    - set vpn ipsec esp-group ONPREM lifetime '3600'
    - set vpn ipsec esp-group ONPREM mode 'tunnel'
    - set vpn ipsec esp-group ONPREM pfs 'dh-group19'
    - set vpn ipsec esp-group ONPREM proposal 1 encryption 'aes256'
    - set vpn ipsec esp-group ONPREM proposal 1 hash 'sha256'
    - set vpn ipsec ike-group ONPREM key-exchange 'ikev2'
    - set vpn ipsec ike-group ONPREM lifetime '28800'
    - set vpn ipsec ike-group ONPREM ikev2-reauth
    - set vpn ipsec ike-group ONPREM dead-peer-detection action 'clear'
    - set vpn ipsec ike-group ONPREM dead-peer-detection interval '15'
    - set vpn ipsec ike-group ONPREM close-action 'none'
    - set vpn ipsec ike-group ONPREM proposal 1 dh-group '19'
    - set vpn ipsec ike-group ONPREM proposal 1 encryption 'aes256'
    - set vpn ipsec ike-group ONPREM proposal 1 hash 'sha256'
    - set vpn ipsec authentication psk ONPREM id '${ipsec_id}'
    - set vpn ipsec authentication psk ONPREM id '${on_prem_ipsec_id}'
    - set vpn ipsec authentication psk ONPREM secret '${ipsec_psk}'
    - set vpn ipsec site-to-site peer ONPREM authentication mode 'pre-shared-secret'
    - set vpn ipsec site-to-site peer ONPREM authentication local-id '${ipsec_id}'
    - set vpn ipsec site-to-site peer ONPREM authentication remote-id '${on_prem_ipsec_id}'
    - set vpn ipsec site-to-site peer ONPREM connection-type 'none'
    - set vpn ipsec site-to-site peer ONPREM description 'Passive side - on-prem VyOS initiates'
    - set vpn ipsec site-to-site peer ONPREM ike-group 'ONPREM'
    - set vpn ipsec site-to-site peer ONPREM ikev2-reauth 'inherit'
    - set vpn ipsec site-to-site peer ONPREM local-address '${vyos_pub_nic_ip}'
    - set vpn ipsec site-to-site peer ONPREM remote-address 'any'
    - set vpn ipsec site-to-site peer ONPREM vti bind 'vti1'
    - set vpn ipsec site-to-site peer ONPREM vti esp-group 'ONPREM'

    # ---------------- BGP to on-prem over the tunnel
    - set protocols bgp system-as '${vyos_bgp_as_number}'
    - set protocols bgp address-family ipv4-unicast network ${spoke_prefix}
    - set protocols bgp address-family ipv4-unicast network ${dmz_workload_prefix}
    - set protocols bgp neighbor ${vti_peer} remote-as '${on_prem_bgp_as_number}'
    - set protocols bgp neighbor ${vti_peer} update-source '${vti_local}'
    - set protocols bgp neighbor ${vti_peer} disable-connected-check
    - set protocols bgp neighbor ${vti_peer} timers holdtime '30'
    - set protocols bgp neighbor ${vti_peer} timers keepalive '10'
    - set protocols bgp neighbor ${vti_peer} address-family ipv4-unicast soft-reconfiguration inbound
