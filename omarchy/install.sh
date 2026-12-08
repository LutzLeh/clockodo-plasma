#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
data_dir=${XDG_DATA_HOME:-"$HOME/.local/share"}
config_dir=${XDG_CONFIG_HOME:-"$HOME/.config"}
app_dir="$data_dir/clockodo-omarchy"
unit_dir="$config_dir/systemd/user"
dbus_dir="$data_dir/dbus-1/services"
plugin_id=io.github.lutzleh.clockodo
plugin_dir="$config_dir/omarchy/plugins/$plugin_id"

omarchy plugin validate "$root/omarchy/plugin"
install -d -m 700 "$app_dir"
uv venv --allow-existing --python /usr/bin/python "$app_dir/venv"
uv pip install --reinstall-package clockodo-plasma --python "$app_dir/venv/bin/python" "$root"

install -d "$unit_dir" "$dbus_dir" "$plugin_dir/i18n"
python3 - "$app_dir/venv/bin/python" "$unit_dir/clockodo-plasma.service" "$dbus_dir" <<'PY'
import sys
from pathlib import Path

python, destination, services = sys.argv[1:]
if not python.startswith("/") or any(ch in python for ch in "\r\n"):
    raise SystemExit("Expected an absolute Python path without line breaks")
quoted = python.replace("\\", "\\\\").replace('"', '\\"')
unit_path = quoted.replace("%", "%%")
unit = f"""[Unit]
Description=Clockodo background service for Omarchy
PartOf=graphical-session.target

[Service]
Type=dbus
BusName=io.github.jmatthiesen81.ClockodoPlasma
ExecStart=:"{unit_path}" -I -m clockodo_plasma.main
Restart=on-failure
RestartSec=5
NoNewPrivileges=yes
"""
Path(destination).write_text(unit)
bus_name = "io.github.jmatthiesen81.ClockodoPlasma"
Path(services, f"{bus_name}.service").write_text(
    f'[D-BUS Service]\nName={bus_name}\nExec="{quoted}"'
    " -I -m clockodo_plasma.main\nSystemdService=clockodo-plasma.service\n"
)
PY
install -m 644 "$root/omarchy/plugin/"*.qml "$root/omarchy/plugin/Model.js" "$plugin_dir/"
install -m 644 "$root/omarchy/plugin/i18n/"*.json "$plugin_dir/i18n/"
install -m 644 "$root/omarchy/plugin/manifest.json" "$plugin_dir/"

systemctl --user daemon-reload
systemctl --user try-restart clockodo-plasma.service

widget_is_in_bar() {
    jq -e --arg id "$plugin_id" '
      any(.bar.layout[]?[]?; (. == $id) or (.id? == $id))
    ' "$config_dir/omarchy/shell.json" >/dev/null 2>&1
}

if ! widget_is_in_bar; then
    omarchy bar put "$plugin_id" --section right
    if ! widget_is_in_bar; then
        printf '%s\n' "The plugin is installed. Run this installer again with the Omarchy bar running." >&2
        exit 1
    fi
fi
