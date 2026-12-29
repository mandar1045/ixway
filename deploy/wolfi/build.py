#!/usr/bin/env python3
"""Build a native OSS candidate from the reviewed Wolfi APK locks."""

import argparse
import json
import os
import re
from pathlib import Path
import subprocess
import tempfile

RECIPE = Path(__file__).resolve().parent
ROOT = RECIPE.parents[1]
ARCH = {"aarch64": "arm64", "arm64": "arm64", "x86_64": "amd64", "amd64": "amd64"}


def check_locks(builder, runtime, otp):
    def packages(lock):
        result = {}
        for package in lock["contents"]["packages"]:
            key = (package["architecture"], package["name"])
            if key in result:
                raise ValueError(f"Duplicate Wolfi package: {key}")
            result[key] = (package["version"], package["checksum"], package["data"]["checksum"])
        return result

    build, run = packages(builder), packages(runtime)
    for architecture in ("aarch64", "x86_64"):
        otp_package = run.get((architecture, "erlang-" + otp.split(".")[0]))
        if otp_package is None or otp_package[0].split("-r")[0] != otp:
            raise ValueError(f"Expected Erlang/OTP {otp} for {architecture}")
    for key, pin in run.items():
        if pin != build.get(key):
            raise ValueError(f"Builder/runtime package mismatch: {key}")


def build_base(name, output, architecture):
    layout = output / name
    layout.mkdir()
    subprocess.run(
        ["apko", "build", f"{name}.yaml", f"ixway-wolfi-{name}:candidate", str(layout),
         "--lockfile", f"{name}.lock.json", "--arch", architecture, "--vcs=false",
         "--sbom-path", str(layout)], cwd=RECIPE, check=True,
    )
    index = json.loads((layout / "index.json").read_bytes())
    digest, = (entry["digest"] for entry in index["manifests"]
               if entry.get("platform") == {"os": "linux", "architecture": architecture})
    return f"oci-layout://{layout}@{digest}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", help="Local candidate image tag")
    parser.add_argument("--version", default="2026.12.2-local", help="Version packaged into the release")
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[a-zA-Z0-9.-]+)?", args.version):
        parser.error("Expected an immutable semantic version")
    locks = [json.loads((RECIPE / f"{name}.lock.json").read_bytes())
             for name in ("builder", "runtime")]
    versions = dict(line.split() for line in (ROOT / ".tool-versions").read_text().splitlines()
                    if line.strip() and not line.lstrip().startswith("#"))
    check_locks(*locks, versions["erlang"])
    os_arch = subprocess.check_output(
        ["docker", "info", "--format", "{{.OSType}}/{{.Architecture}}"], text=True
    ).strip().split("/")
    if os_arch[0] != "linux" or os_arch[1] not in ARCH:
        raise SystemExit("A native Linux amd64 or arm64 Docker daemon is required")
    arch = ARCH[os_arch[1]]
    if os.environ.get("CONTAINER_PLATFORM", "linux/" + arch) != "linux/" + arch:
        raise SystemExit("Requested platform differs from the native Docker engine")
    # Keep the OCI layouts outside the Docker build context, on the client.
    with tempfile.TemporaryDirectory(prefix="ixway-wolfi-") as temporary:
        output = Path(temporary).resolve()
        env = dict(os.environ, PLATFORM=f"linux/{arch}", IMAGE=args.image, VERSION=args.version,
                   REVISION=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                   BUILDER_CONTEXT=build_base("builder", output, arch),
                   RUNTIME_CONTEXT=build_base("runtime", output, arch))
        subprocess.run(
            ["docker", "buildx", "bake", "-f", str(RECIPE / "docker-bake.hcl"),
             f"--allow=fs.read={output / 'builder'}", f"--allow=fs.read={output / 'runtime'}",
             "--load", "candidate"], cwd=ROOT, env=env, check=True,
        )


if __name__ == "__main__":
    main()
