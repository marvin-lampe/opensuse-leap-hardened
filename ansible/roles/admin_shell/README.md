# admin_shell

Shell and editor for the admin users (`admin_shell_users`, `root` included explicitly):

- **ble.sh** (Bash Line Editor: syntax highlighting, completion, vi/emacs editing) built from git at a
  **pinned commit** and installed once for all users in `/usr/local/share/blesh`. Updating is a
  one-line change of `admin_shell_blesh_version`; the role then rebuilds (`make install`, a few
  seconds). Users who cannot write to the install directory get ble.sh's cache in `~/.cache/blesh`
- only two lines of each user's `.bashrc` are managed, at the positions ble.sh asks for: `source …
  --attach=none` at the start and `ble-attach` at the end. A missing `.bashrc` is created; everything
  else in an existing one stays the user's
- **Neovim** from the official release (LuaJIT build) instead of the distribution package:
  `nvim-update` downloads the latest release into `/opt/nvim-<version>`, verifies it against the
  sha256 digest GitHub publishes, switches `/usr/local/bin/nvim` and keeps the previous version. A
  weekly timer runs it (sandboxed: only `/opt` and `/usr/local/bin` writable); the role runs it once
  if Neovim is missing
- the **Neovim configuration** comes from a directory on the control node (`admin_shell_nvim_config_dir`),
  **outside** the inventory directory (Ansible parses every file in a directory inventory as an
  inventory source), and is copied to `~/.config/nvim` of every admin user. With
  Neovim's built-in plugin manager the lock file (`nvim-pack-lock.json`) pins the plugins: a fresh
  server installs exactly the same versions on the first start
- `admin_shell_legacy_paths` removes leftovers of a manual setup, e.g. a per-user ble.sh copy

Personal configuration (editor settings, aliases) belongs in the private inventory; the lab uses a
small sample `init.vim` without plugins.
