# borg_client

Nightly borg backup to an append-only repository on another host:

- SSH key generated **on the client** (`regenerate: never`, an existing key is
  never touched); only the public key leaves the host
- repository passphrase from ansible-vault, written root-only without log or diff
- `/root/.ssh/config` entry with `IdentitiesOnly yes`, server host key in `known_hosts`
- script with an optional MariaDB dump; borg exit code 1 (warning) counts as success
- sandboxed `borg-backup.service` (see `files/20-hardening.conf`) and a timer;
  the `OnFailure=` alert comes from the `notifications` role

`borg_client_init_repo` creates the repository and is meant for the lab only;
in production the role only runs a read-only `borg info` and warns if it fails.
With `borg_client_server_inventory_host` (lab) the server is managed by the
same run: the role reads its host key and adds the client key there.

Restore smoke test: `ansible-playbook playbooks/restore-test.yml` runs a backup, extracts
two small paths from `/etc` and compares them with the live files. It proves that
the backup, repository access, passphrase and extraction work. It does not cover
the database dump or application data: that is the job of a full restore drill.

With `repokey` encryption the key is stored in the repository. Keep the output of
`borg key export` and the passphrase in a second place (password manager):
without them a damaged repository cannot be decrypted.
