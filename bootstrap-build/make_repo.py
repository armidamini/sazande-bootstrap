#!/usr/bin/env python3
"""Builds dists/stable/main/binary-<arch>/Packages for apt/pool/*.deb and the bootstrap manifest.json
consumed by Sazande Studio (schema 1, see toolchain/manifest/BootstrapManifest.kt)."""
import argparse, hashlib, io, json, os, re, subprocess, tarfile

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""): h.update(chunk)
    return h.hexdigest()

def control(deb):
    out = subprocess.run(["dpkg-deb", "-f", deb], check=True, capture_output=True, text=True).stdout
    return out.strip()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-url", required=True); ap.add_argument("--out", required=True)
    ap.add_argument("--archs", nargs="+", required=True)
    a = ap.parse_args()
    pool = os.path.join(a.out, "apt", "pool")
    # GitHub release asset names allow only [A-Za-z0-9._-]; it silently rewrites others (e.g. the
    # epoch colon in "ca-certificates_1:2026..."), which would break Filename in the index.
    for f in os.listdir(pool):
        safe = re.sub(r"[^A-Za-z0-9._-]", ".", f)
        if safe != f: os.replace(os.path.join(pool, f), os.path.join(pool, safe))
    debs = sorted(f for f in os.listdir(pool) if f.endswith(".deb"))
    deb_arch = {"aarch64": "aarch64", "arm": "arm", "x86_64": "x86_64", "i686": "i686"}
    for arch in a.archs:
        entries = []
        for f in debs:
            p = os.path.join(pool, f); c = control(p)
            arch_field = next((l.split(":", 1)[1].strip() for l in c.splitlines() if l.startswith("Architecture:")), "")
            if arch_field not in (deb_arch[arch], "all"): continue
            entries.append(c + f"\nFilename: {f}\nSize: {os.path.getsize(p)}\nSHA256: {sha256(p)}")
        # GitHub Releases are flat, so the index and the .deb files sit side by side.
        open(os.path.join(pool, f"Packages-{arch}"), "w").write("\n\n".join(entries) + "\n")
    manifest = {"schema": 1, "prefix": "/data/data/ir.sazande.studio/files/usr",
                "aptRepository": a.base_url.rstrip("/"), "bootstraps": {}, "nativeTools": {},
                "packagesIndex": {arch: f"{a.base_url.rstrip('/')}/Packages-{arch}" for arch in a.archs}}
    for arch in a.archs:
        z = os.path.join(a.out, f"bootstrap-{arch}.zip")
        manifest["bootstraps"][arch] = {"url": f"{a.base_url.rstrip('/')}/bootstrap-{arch}.zip",
            "size": os.path.getsize(z), "sha256": sha256(z), "version": os.environ.get("BOOTSTRAP_VERSION", "1")}
        n = os.path.join(a.out, f"android-sdk-tools-{arch}.zip")
        if os.path.exists(n):
            manifest["nativeTools"][arch] = {"url": f"{a.base_url.rstrip('/')}/android-sdk-tools-{arch}.zip",
                "size": os.path.getsize(n), "sha256": sha256(n), "version": os.environ.get("NATIVE_TOOLS_VERSION", "35.0.2")}
    json.dump(manifest, open(os.path.join(a.out, "manifest.json"), "w"), indent=2)

if __name__ == "__main__": main()
