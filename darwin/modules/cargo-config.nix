{ config, lib, ... }:

# One cargo configuration on every host (the User, 2026-12-08: "consolidated
# and managed like cattle, not pets"). Every cargo build anywhere under $HOME
# puts its build output in ONE root per host, keyed per workspace:
#   /Volumes/AIML/anemnez/build/unregistered/{workspace-path-hash} where the
#   AIML volume exists, else ~/.anemnez/build/unregistered/{...}.
# That root is Horai's space-root catch-all, which Horai measures and ages
# (BUILD-CACHE.md bc-4). Horai homes set CARGO_BUILD_BUILD_DIR, which
# overrides this. Every byte in it is cattle: it is rebuilt on demand.
#
# Activation writes ~/.cargo/config.toml whole at every switch (it stays a real
# file, so `cargo login` and registry setup can still read it), and retires
# the per-tree ~/personal and ~/work configs that sent builds elsewhere.
# Edit here, never by hand: a hand edit is replaced at the next switch.
# ergon:P/bytes-have-owners; the GC kernel by class replaces this baseline.

let
  home = config.home.homeDirectory;
  body = root: ''
    # Managed by dot-config: darwin/modules/cargo-config.nix. Written whole at
    # every switch; a hand edit here is replaced. Edit the module instead.

    [registry]
    global-credential-providers = ["cargo:token"]

    # p6m-run's credential is stored at user level (credentials.toml), so its index belongs here too.
    [registries.p6m-run]
    index = "sparse+https://p6m.jfrog.io/artifactory/api/cargo/p6m-run-cargo-local/index/"

    # The house crates index, served by this host's Artichoke.
    [registries.artichoke]
    index = "sparse+http://127.0.0.1:7787/crates/index/"
    credential-provider = "cargo:token"

    [http]
    cainfo = "/etc/ssl/cert.pem"

    # Every workspace's build output in the host's one build root, keyed per
    # workspace. Incremental caches were most of the 2.4 TB build-up (2026-10-27).
    [build]
    build-dir = "${root}/{workspace-path-hash}"
    incremental = false

    # File and line in every backtrace, without full debug info: measured on Ergon,
    # 14% less CPU clean, 29% less after one change, 26% less disk (2026-12-14).
    # This beats a workspace's own [profile.dev], so it has one home: here. For a
    # debugger's local variables, set CARGO_PROFILE_DEV_DEBUG=2 for that one run.
    # Never name a rustc-wrapper in this file: Herald keeps releases off the
    # compile cache by environment, and a wrapper named here would pass it by.
    [profile.dev]
    debug = "line-tables-only"

    # Test scratch space off the shared macOS temp dir (test-tmp-sweep reclaims it).
    [env]
    TMPDIR = { value = "${home}/.cache/test-tmp", force = true }
  '';
in
{
  home.activation.cargoConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -d /Volumes/AIML ]; then root=/Volumes/AIML/anemnez/build/unregistered
    else root="${home}/.anemnez/build/unregistered"; fi
    mkdir -p "${home}/.cargo" "$root"
    new="${home}/.cargo/config.toml.new"
    cat > "$new" <<EOF
${body "$root"}
EOF
    if ! cmp -s "$new" "${home}/.cargo/config.toml"; then
      [ -f "${home}/.cargo/config.toml" ] && [ ! -f "${home}/.cargo/config.toml.pre-cattle" ] \
        && cp -p "${home}/.cargo/config.toml" "${home}/.cargo/config.toml.pre-cattle"
      mv "$new" "${home}/.cargo/config.toml"
      echo "cargo: ~/.cargo/config.toml written, build root $root" >&2
    else
      rm -f "$new"
    fi
    for tree in personal work; do
      f="${home}/$tree/.cargo/config.toml"
      if [ -f "$f" ]; then
        mv "$f" "$f.retired-2026-12-08"
        echo "cargo: retired ~/$tree/.cargo/config.toml (the one config covers it)" >&2
      fi
    done
  '';
}
