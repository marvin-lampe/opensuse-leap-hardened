# wireguard

One WireGuard tunnel as a NetworkManager connection:

- writes `/etc/NetworkManager/system-connections/<interface>.nmconnection` (root, 0600) in
  NetworkManager's own keyfile format: the `community.general.nmcli` module and the `nmcli`
  command cannot set WireGuard peers
- private key and pre-shared key from ansible-vault; the keyfile is written without log or diff
  (a check run only reports *whether* it would change)
- the public key is derived on the host (`wg pubkey`); with `-v` the role prints it for a peer that
  is not managed here. In the lab both ends are managed: `inventory_host` takes the peer's key from the same run
- keys come from the vault, not generated on the host: after a reinstall the server gets the same
  key back and the peer needs no change
- the connection is re-activated only when the keyfile really changes. The tunnel is often the path
  the run itself uses (production goes through a bastion and this tunnel), so a re-activation would
  cut it briefly. There is no "managed by Ansible" header in the file for the same reason: a hand-made
  connection with the same content stays unchanged, byte for byte
- keep the UUID of an existing connection (`wireguard_connection_uuid`); otherwise it is derived
  from host and interface
- `wireguard_legacy_files` removes files of a manual setup (e.g. a key written by `wg genkey`)
  after the keyfile is in place
- firewall rules stay in the firewall role: port in `public`, tunnel interface in `drop`, single
  exceptions as rich rules (`playbooks/group_vars/vps.yml`)

Lab: `node1` listens like the VPS, `backup1` connects like the home server (endpoint, keepalive).
`wireguard_verify_handshake` fails the run unless every peer completes a handshake within 30 seconds.
Proof that tunnel and firewall work together, from `backup1`: SSH to `10.10.10.1` is accepted by the
rich rule, any other port is dropped:

```
ansible backup1 -m ansible.builtin.shell -a "timeout 5 bash -c '</dev/tcp/10.10.10.1/22' && echo ssh-open"
ansible backup1 -m ansible.builtin.shell -a "timeout 5 bash -c '</dev/tcp/10.10.10.1/80' || echo port80-dropped"
```

Production: take over a connection set up by hand only when a `--check --diff` reports the keyfile
as unchanged; then the run does not touch the tunnel.
