# WANix

**WANix** (**W**rapper **A**round **[Nix](https://nixos.org/)**) — turn any Git repository in the world into a reproducible [Nix](https://nixos.org/) derivation, a distroless OCI container, and a verifiable SBOM—without touching upstream code or burning LLM tokens.

## Why WANix?

[Nix](https://nixos.org/) gives you hermetic builds, minimal distroless containers, instant rollbacks, and cryptographic supply-chain provenance—but historically required every upstream repo to adopt Nix or an engineer to hand-write brittle derivations.

**wanix flips Nix to the consumer side.** Point `wanix compose` at any public GitHub repo, private GitLab repo over SSH, or monorepo subdirectory, and it automatically detects the toolchain, synthesizes a clean standard `./nix/<name>.nix` derivation, wires `flake.nix`, and iteratively heals missing dependencies and hashes until the build succeeds. Pair it with `wanix oci` and `wanix provenance` to turn arbitrary source repos into clean-room OCI images with CycloneDX 1.5 SBOMs and SLSA v1.0 attestations—all routed through your corporate Artifactory mirrors if configured.

## Token-Less Brain & Self-Healing Refinement

Unlike agentic build wrappers that burn thousands of LLM tokens guessing package names and retrying Dockerfiles, `wanix` ships with a **local, zero-token learning brain**:

- **256-dim `F32x4` SIMD NCM Brain (`.wanix/wanix.db`)**: Maps raw compiler/linker/Autoconf symbols (`sqlite3.h`, `-lraylib`, `wasm-ld`, `icu-uc`, `bison`) to exact `nixpkgs` attributes offline in `<2ms`, with zero API keys and zero token cost.
- **Continuous Local Refinement**: Every `wanix teach <query> <attr>` and `wanix index` (which harvests binaries from your local `/nix/store`) updates the persisted SIMD weights in SQLite, so lookup accuracy improves over time for your specific stack and internal tools.
- **Deterministic Self-Healing Loop**: During `wanix compose`, a pure neuro-symbolic diagnoser (`src/core/doctor.mz`) intercepts Nix build failures—SRI hash mismatches, missing C headers, `pkg-config` modules, linker `-l` flags, missing CLI tools, and Autoconf `configure: error:` dependencies—patches `./nix/<name>.nix` automatically, and retries until the derivation converges (for example, composing `postgres/postgres` from raw source auto-heals `icu`, `bison`, `flex`, `perl`, `readline.dev`, and `zlib.dev` in sequence with zero manual edits).

## Supported Toolchains & Capabilities

| Toolchain / Ecosystem | Detection | Nix Builder Strategy | Auto-Heal & Enterprise Features |
| :--- | :--- | :--- | :--- |
| **Rust** | `Cargo.toml` (+ `Cargo.lock`) | `pkgs.rustPlatform.buildRustPackage` | Auto-heals `cargoHash` (when lockless), missing C headers/libs, and `pkg-config`. |
| **Go** | `go.mod` | `pkgs.buildGoModule` | Auto-heals `vendorHash`; honors `[registries] goproxy` from `wanix.toml`. |
| **C / C++ (Autoconf & Make)** | `Makefile`, `GNUmakefile`, `configure` | `pkgs.stdenv.mkDerivation` | Parallel builds (`enableParallelBuilding = true`); auto-heals missing headers, `-l` libs, `pkg-config`, and Autoconf `configure: error:` deps. |
| **C / C++ (CMake)** | `CMakeLists.txt` | `pkgs.stdenv.mkDerivation` + `cmake` / `ninja` | Auto-heals missing headers, libraries, and native build tools. |
| **Zig** | `build.zig` | `pkgs.stdenv.mkDerivation` + `zig` | Standard Zig build hook with hermetic cache setup. |
| **Python** | `pyproject.toml`, `requirements.txt` | `buildPythonApplication` or FOD Wheelhouse | Switches to hash-locked FOD wheelhouse mode when `[registries] pypi` is configured (supports private/internal wheels absent from nixpkgs). |
| **Node.js (npm / pnpm / yarn)** | `package.json` + lockfile | `buildNpmPackage` / `pnpm` / `yarn` | Auto-heals `npmDepsHash` / deps hashes; honors `[registries] npm` and `ca_bundle`. |
| **Java (Maven)** | `pom.xml` | `pkgs.maven.buildMavenPackage` | Multi-module & Spring Boot fat JAR support; auto-heals `mvnHash`; generates `settings.xml` mirror from `[registries] maven`. |
| **Java (Gradle)** | `build.gradle` / `.kts` | `stdenv.mkDerivation` + Gradle `mitmCache` | Detects `bootJar` / `shadowJar`, SHA-256 locks Gradle deps (`nix/<name>-deps.json`). |
| **Helm Charts** | `Chart.yaml` | `pkgs.stdenv.mkDerivation` (packaged chart) | Packages Helm charts (including monorepo `--subdir`) into reproducible `/nix/store` outputs. |
| **Existing Nix Flakes** | `flake.nix` | Flake passthrough input | Wires upstream flake directly into your project's `flake.nix` without rewriting it. |
| **Any Composed Pkg / JAR / Attr $\rightarrow$ OCI** | `wanix oci` / `--oci` | `pkgs.dockerTools.buildLayeredImage` | Minimal distroless `.tar.gz` OCI image (`linux/amd64`, `linux/arm64`), custom entrypoint, ports, env, extra pkgs, and corporate CA injection. |

All strategies support **public GitHub/GitLab**, **private GitLab/SSH repos** (`flake = false` inputs), **monorepo `--subdir` targeting**, **`--submodules`**, **corporate CA bundles**, **binary cache setup/push**, and **CycloneDX 1.5 / SLSA v1.0** provenance export.

## Benchmarks (Zero-Touch Composition)

Measured end-to-end via `wanix compose <url> --ref <tag>` on Apple Silicon macOS (zero manual edits to any generated `.nix` file):

| Repository | Ref | Language / Framework | Nix Builder | Automatic Retries (Heals) | LLM Tokens Used | End-to-End Time |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **[postgres/postgres](https://github.com/postgres/postgres)** | `REL_17_2` | C (Autoconf + Make) | `stdenv.mkDerivation` | **6** (`icu`, `bison`, `flex`, `perl`, `readline.dev`, `zlib.dev`) | **0** | **69.9s** *(~69s heal loop + build)* |
| **[redis/redis](https://github.com/redis/redis)** | `7.4.1` | C (GNU Make) | `stdenv.mkDerivation` | **0** *(first-shot)* | **0** | **35.5s** *(32.6s build)* |
| **[BurntSushi/ripgrep](https://github.com/BurntSushi/ripgrep)** | `14.1.1` | Rust (Cargo) | `buildRustPackage` | **0** *(first-shot)* | **0** | **24.4s** *(22.3s build)* |
| **[nats-io/nats-server](https://github.com/nats-io/nats-server)** | `v2.10.22` | Go (Go Modules) | `buildGoModule` | **1** (`vendorHash` SRI patch) | **0** | **23.6s** *(15.1s final build)* |
| **[yt-dlp/yt-dlp](https://github.com/yt-dlp/yt-dlp)** | `2024.12.23` | Python (Hatchling / PEP 517) | `buildPythonApplication` | **0** *(first-shot)* | **0** | **20.0s** *(17.2s build)* |
| **[facebook/zstd](https://github.com/facebook/zstd)** | `v1.5.6` | C (GNU Make) | `stdenv.mkDerivation` | **0** *(first-shot)* | **0** | **16.2s** *(12.9s build)* |
| **[junegunn/fzf](https://github.com/junegunn/fzf)** | `v0.56.3` | Go (Go Modules) | `buildGoModule` | **1** (`vendorHash` SRI patch) | **0** | **15.1s** *(8.2s final build)* |
| **[psf/black](https://github.com/psf/black)** | `24.10.0` | Python (Hatchling / PEP 517) | `buildPythonApplication` | **0** *(first-shot)* | **0** | **6.4s** *(4.1s build)* |

> Every heal decision above was performed offline by `wanix`'s deterministic neuro-symbolic doctor + 256-dim SIMD lookup brain (`0` LLM tokens, `0ms` per heal step).

---

## Building

Requires [Maza](https://github.com/murtazashah/maza) and Nix (with flakes enabled):

```bash
./build.sh
# builds ./bin/wanix
```

---

## CLI Reference

### TUI & Flake Management

| Command | Description |
| :--- | :--- |
| `wanix [dir]` | Open the interactive lazygit-style TUI (defaults to current directory). |
| `wanix init [--dir D] [--force] [--nixpkgs URL]` | Scan the repo and generate a clean multi-system `flake.nix`. |
| `wanix scan [--dir D] [--json]` | Detect toolchains, manifests, and C `#includes` and recommend nixpkgs attributes. |
| `wanix find <query> [--top N] [--json]` | `<2ms` offline lookup from binary, C header, library, or name to nixpkgs attr. |
| `wanix teach <query> <attr>` | Teach the local SIMD lookup brain a custom alias. |
| `wanix add <pkg...> [--dir D]` | Add packages to `flake.nix` (auto-snapshots `flake.nix` & `flake.lock`). |
| `wanix remove <pkg...> [--dir D]` | Remove packages from `flake.nix` (alias: `rm`; auto-snapshots). |

### Dynamic Composition & OCI Images

```bash
# Compose any public or private Git repo into ./nix/<name>.nix and build it
wanix compose <url> \
  [--ref <branch|tag|rev>] \
  [--name <pkg-name>] \
  [--subdir <path/in/monorepo>] \
  [--submodules] \
  [--lfs] \
  [--jdk <nixpkgs-jdk-attr>] \
  [--mvn-flags "<flags>"] \
  [--gradle-task <task>] \
  [--build-flags "<any-extra-flags>"] \  # generic framework-agnostic pass-through (Rust, Go, CMake, Make, Maven, Gradle, etc.)
  [--oci] \
  [--max-retries 8] \
  [--dry-run] \
  [--dir D] [--json]

# Wrap any composed package, JAR/WAR, or nixpkgs attribute as a minimal OCI image
wanix oci <pkg> \
  [--arch linux/amd64|linux/arm64] \
  [--entrypoint <cmd>] \
  [--jar <glob-or-name>] \
  [--port <port>]... \
  [--env KEY=VAL]... \
  [--with <nixpkgs-attr>]... \
  [--dry-run] \
  [--dir D] [--json]
```

**Examples:**

```bash
# Compose a Go/Rust CLI from GitHub and emit a distroless OCI tarball in one step
wanix compose https://github.com/junegunn/fzf --oci

# Compose a subdirectory from a private GitLab repo over SSH
wanix compose git+ssh://git@gitlab.corp/team/monorepo.git --subdir services/api --ref main --oci

# Wrap a composed package with custom runtime config for linux/amd64
wanix oci api --arch linux/amd64 --port 8080 --env LOG_LEVEL=info --with cacert
```

### Binary Caches & Supply-Chain Provenance

| Command | Description |
| :--- | :--- |
| `wanix cache setup <url> [pubkey] [--dir D]` | Wire an S3, GCS, or Artifactory binary cache substituter into `flake.nix`. |
| `wanix cache push <dest> [target] [--secret-key path] [--dir D]` | Sign and push a realized Nix closure to an S3/GCS/file binary cache. |
| `wanix check [target] [--offline] [--json]` | Pre-flight `cache.nixos.org` hit/miss & closure size radar before building. |
| `wanix provenance [target] [--format cyclonedx\|slsa\|json] [--dir D]` | Export CycloneDX 1.5 SBOM, in-toto/SLSA v1.0 provenance, or full closure audit. |

**Examples:**

```bash
# Export a CycloneDX 1.5 SBOM (for Dependency-Track, Trivy, Grype, Artifactory Xray)
wanix provenance .#api-image --format cyclonedx > sbom.cdx.json

# Export an in-toto / SLSA v1.0 attestation statement (ready for `cosign attest`)
wanix provenance .#api-image --format slsa > provenance.slsa.json
```

### Diagnostics, Safety & Integrations

| Command | Description |
| :--- | :--- |
| `wanix doctor [--fix] [-- <cmd...>]` | Diagnose Nix stderr (via stdin pipe or by wrapping `<cmd...>`) and optionally auto-fix. |
| `wanix vet [--apply] [--dir D] [--json]` | Safely preview `nix flake update` lock diffs before applying them. |
| `wanix rollback [id] [--dir D]` | Restore a previous `flake.nix` + `flake.lock` snapshot from `.wanix/wanix.db`. |
| `wanix sh2-sync [--dir D]` | Sync hermetic `/nix/store` `PATH` and compiler env vars into `sh2.toml [profiles.nix]`. |
| `wanix index [--dir D]` | Index local `/nix/store` binaries into the local SQLite catalog. |
| `wanix stats [--dir D]` | Show catalog size, snapshots, and local lookup brain stats. |
| `wanix mcp [--dir D]` | Run the JSON-RPC 2.0 stdio MCP server for coding agents. |

---

## Configuration (`wanix.toml`)

Place a `wanix.toml` file in your project root to route language-ecosystem dependency fetches through corporate/Artifactory mirrors (including age-gated proxies) and inject a custom root CA certificate into synthesized derivations and OCI images.

```toml
[registries]
# Go module proxy & private module bypass (injects GOPROXY / GOPRIVATE / GONOSUMDB)
goproxy = "https://artifactory.corp.internal/artifactory/api/go/go-virtual"
goprivate = "gitlab.corp.internal/*"

# Maven mirror (defaults to <mirrorOf>central</mirrorOf>; or pass your own settings.xml)
maven = "https://artifactory.corp.internal/artifactory/maven-virtual"
mirror_of = "central"
# maven_settings = "ci/settings.xml"

# npm / pnpm / yarn registry (injects npm_config_registry unless in-repo scoped .npmrc is present)
npm = "https://artifactory.corp.internal/artifactory/api/npm/npm-virtual"

# PyPI index + optional extra index (switches Python builds to FOD wheelhouse mode)
pypi = "https://artifactory.corp.internal/artifactory/api/pypi/pypi-virtual/simple"
# pypi_extra = "https://artifactory.corp.internal/artifactory/api/pypi/internal-wheels/simple"

# Corporate root CA PEM path relative to project root (alias: `ca`)
# Injects SSL_CERT_FILE and NODE_EXTRA_CA_CERTS into builds and OCI images
ca_bundle = "certs/corp-ca.pem"
```

### How each `[registries]` override behaves

| Key | Applies To | Behavior |
| :--- | :--- | :--- |
| `goproxy` | Go (`go_module`) | Sets `GOPROXY` in the generated derivation so `buildGoModule` fetches exclusively through your mirror. |
| `maven` | Java Maven (`java_maven`) | Synthesizes a Nix `settings.xml` mirror (`<mirrorOf>*</mirrorOf>`) and sets `mvnParameters`. |
| `npm` | Node (`node_npm`, `node_pnpm`, `node_yarn`) | Sets `npm_config_registry` in the derivation environment. |
| `pypi` | Python (`python_pyproject`, `python_wheels`) | Automatically switches to fixed-output-derivation (FOD) wheelhouse mode with `PIP_INDEX_URL`, allowing private/internal wheels to be hash-locked reproducibly. |
| `ca_bundle` / `ca` | All composed derivations & OCI images | Wires `SSL_CERT_FILE` and `NODE_EXTRA_CA_CERTS` to the relative PEM path so TLS validation succeeds behind corporate MITM/internal CAs. |

All active `[registries]` entries and configured binary cache substituters are automatically surfaced in `wanix provenance` outputs (JSON, CycloneDX 1.5, and SLSA v1.0) for compliance auditing.

---

## MCP Server (Coding Agents)

Start the stdio MCP server with:

```bash
wanix mcp --dir /path/to/project
```

Exposed tools:
- `wanix_find` — Offline `<2ms` binary/header/lib to nixpkgs lookup
- `wanix_scan` — Scan repo manifests & C `#includes` for recommended packages
- `wanix_add` — Add nixpkgs packages to `flake.nix` with automatic snapshotting
- `wanix_compose` — Compose & build any Git repo (or subdir/Helm/OCI) with self-healing
- `wanix_oci` — Wrap any composed package, JAR, or nixpkgs attr as an OCI image
- `wanix_provenance` — Export JSON, CycloneDX 1.5 SBOM, or SLSA v1.0 provenance
- `wanix_cache` — Configure (`setup`) or upload (`push`) binary caches
- `wanix_check_cache` — Pre-flight `cache.nixos.org` hit/miss & closure radar
- `wanix_diagnose` — Translate raw Nix stderr into root cause + exact fix
- `wanix_rollback` — Roll back `flake.nix` and `flake.lock` to a previous snapshot
- `wanix_sh2_sync` — Sync Nix devShell environment into `sh2.toml`

---

## Running in Docker (Without Installing Nix Locally)

If you want to try or demo `wanix` on a machine without Nix installed, you can install Determinate Nix inside a Linux container using `--init none` and `sandbox = false`:

```dockerfile
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y curl git ca-certificates xz-utils

RUN curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix \
    | sh -s -- install linux \
      --init none \
      --no-confirm \
      --extra-conf "sandbox = false"

ENV PATH="/nix/var/nix/profiles/default/bin:${PATH}"
```

Mount a named volume on `/nix` (`-v wanix-nix-store:/nix`) to keep the Nix store warm across container restarts, and copy emitted `.tar.gz` OCI images to a bind-mounted directory to `docker load` and run them on the host.

---

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
