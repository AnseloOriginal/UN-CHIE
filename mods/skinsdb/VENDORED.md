# Vendored third-party mod

This folder is a copy of **SkinDB** from https://github.com/minetest-mods/skinsdb, committed directly into
the UN & CHIE repository (it used to be a git submodule). It is not part of the MIT-licensed game code.

- Upstream commit: `aa6a08b641db4585a7a526a47e3adc0c8816d991`
- License: GPLv3 (see `README.md` in this folder). Skin texture licenses are listed in `meta/`.
- Removed from the copy: upstream's `.git` link, `.github/` and `.gitignore` (the latter would have hidden
  `textures/character*.png`).
- Keep changes here minimal. Game-specific behaviour belongs in `mods/unchie_player`, which wraps SkinDB's API.
