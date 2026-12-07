# Python Tools

[pyproject.toml](pyproject.toml) contains the tools I use frequently, installed in my profile to make them available globally.

`.zshrc` adds `$HOME/.venv/bin` to `PATH`. [installer.sh](./installer.sh) can create this repo’s `.venv` with `uv sync` and symlink `~/.venv` there (prompt, or `--python` / `--no-python`). See [README-installer.md](./README-installer.md).

To recreate or update the venv from a checkout of this repo:

```bash
uvi
```

The function syncs and activates the current project’s virtual environment. For per-directory activation, use a direnv configuration you have reviewed and allowed.

To add a new tool, run:

```bash
uv add <tool>
```

To upgrade a tool, run:

```bash
uv lock --upgrade-package <tool>
```
