#!/usr/bin/env python3
"""package-drift - declared host_vars packages vs what is actually installed.

Mirrors the merge order in ansible/local.yml: common, then (native unless
WSL) arch_native, then exactly one of cachyos/arch_only, then the host
layer. desktop/gaming groups only count when the session is not headless,
same rule as the packages role. AUR package lists are included because
they install through pacman too, and the role's explicit removals are
subtracted.

`pacman -T` decides satisfaction, so a package provided under another
name (or by a -git package) is not a false positive.

Usage: package-drift.py [--json]
Exit: 0 all declared packages satisfied, 1 some are missing, 2 environment
"""
import json
import os
import subprocess
import sys

SRC = os.environ.get("CHEZMOI_SRC", os.path.expanduser("~/.local/share/chezmoi"))
HV = os.path.join(SRC, "ansible", "host_vars")

try:
    import yaml
except ImportError:
    print("package-drift: pyyaml missing", file=sys.stderr)
    sys.exit(2)

# The packages role removes these explicitly (repo transitions/renames).
REMOVALS = {
    "heroic-games-launcher-bin",
    "librewolf-bin",
    "steam-rom-manager-appimage",
    "python-proton-vpn-local-agent",
}


def os_id():
    try:
        for line in open("/etc/os-release"):
            if line.startswith("ID="):
                return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return ""


def is_wsl():
    try:
        return "microsoft" in open("/proc/version").read().lower()
    except OSError:
        return False


def is_headless():
    if os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"):
        return False
    return subprocess.run(
        ["pgrep", "-x", "plasmashell"], capture_output=True).returncode != 0


def load(name):
    p = os.path.join(HV, name + ".yml")
    if not os.path.exists(p):
        return {}
    with open(p, encoding="utf-8") as fh:
        return yaml.safe_load(fh) or {}


def main():
    json_out = "--json" in sys.argv
    host = os.uname().nodename
    ident = os_id()
    wsl = is_wsl()
    headless = False if wsl else is_headless()

    layers = [("common", load("common"))]
    if not wsl:
        layers.append(("arch_native", load("arch_native")))
        if ident == "cachyos":
            layers.append(("cachyos", load("cachyos")))
        elif ident == "arch":
            layers.append(("arch_only", load("arch_only")))
        layers.append((host, load(host)))

    declared = set()
    aur = set()
    for _, d in layers:
        # every *_packages key in the layer, plus AUR lists
        for k, v in d.items():
            if "pnpm" in k or not isinstance(v, list):
                continue
            if k.endswith("_packages"):
                if k.startswith("native_desktop") or k.startswith("native_gaming"):
                    if headless:
                        continue
                declared.update(str(x) for x in v)
            elif k.endswith("_aur_pkgs"):
                if k.startswith("native_desktop") or k.startswith("native_gaming"):
                    if headless:
                        continue
                aur.update(str(x) for x in v)
    declared -= REMOVALS
    declared |= aur

    try:
        installed = subprocess.run(
            ["pacman", "-Qq"], capture_output=True, text=True, check=True
        ).stdout.split()
        missing = subprocess.run(
            ["pacman", "-T", *sorted(declared)],
            capture_output=True, text=True, check=False
        ).stdout.split()
    except (OSError, subprocess.CalledProcessError) as exc:
        print(f"package-drift: pacman failed: {exc}", file=sys.stderr)
        return 2

    report = {
        "host": host,
        "os": ident,
        "headless": headless,
        "layers": [name for name, _ in layers],
        "declared": len(declared),
        "aur": len(aur),
        "installed": len(installed),
        "missing": missing,
    }
    if json_out:
        print(json.dumps(report, indent=2))
    else:
        print(f"package-drift - {host} ({ident}, headless={headless})")
        print(f"  layers   : {' '.join(report['layers'])}")
        print(f"  declared : {len(declared)} ({len(aur)} AUR)")
        print(f"  installed: {len(installed)}")
        print(f"  missing  : {len(missing)}")
        for p in missing[:40]:
            print(f"    {p}")
        if len(missing) > 40:
            print(f"    ... {len(missing) - 40} more")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
