# libadalang_tools-dist

Prebuilt **[libadalang_tools](https://alire.ada.dev/crates/libadalang_tools)** binaries (including **`gnatmetric`**) for CI, so consumers do not rebuild Libadalang on every workflow.

## Build matrix

Build targets live only in [`matrix.json`](matrix.json). Each entry specifies:

| Field | Example | Meaning |
| --- | --- | --- |
| `libadalang_tools_version` | `26.0.0` | Alire crate version to build |
| `runner_image` | `ubuntu-26.04` | GitHub-hosted runner image / OS label |
| `arch` | `x86_64` | Asset architecture label |
| `gnat_native_version` | `15.2.1` | GNAT used to compile that entry |
| `alire_version` | `2.1.0` | Alire (`alr`) used for that entry |

Current matrix (single entry):

| libadalang_tools | runner | arch | gnat_native | alire |
| --- | --- | --- | --- | --- |
| 26.0.0 | ubuntu-26.04 | x86_64 | 15.2.1 | 2.1.0 |

## Releases vs zip names

A **product release** is just a GitHub Release name/tag you choose when publishing (e.g. `v1.0`), marked **latest**. It can hold many zips.

Zip names do **not** include that tag:

```text
libadalang_tools-<LIBADALANG_TOOLS_VERSION>-<RUNNER_IMAGE>-<ARCH>.zip
```

Example asset on release `v1.0`: `libadalang_tools-26.0.0-ubuntu-26.04-x86_64.zip`

Each zip is a relocatable prefix: `bin/`, bundled non-system `lib/`, `env.sh`, and `MANIFEST.txt`.

## Publish a distribution cut (maintainers)

1. Edit `matrix.json` as needed.
2. Run **Actions → Build and release libadalang_tools → Run workflow** with:
   - `create_release`: true
   - `release_tag`: e.g. `v1.0`
3. Every matrix entry is built on its `runner_image`; all zips are uploaded to that release and it is marked **latest**.

Local packaging for one entry (Linux):

```bash
export LIBADALANG_TOOLS_VERSION=26.0.0
export RUNNER_IMAGE=ubuntu-26.04
export ARCH=x86_64
export GNAT_NATIVE_VERSION=15.2.1
export ALIRE_VERSION=2.1.0
./scripts/build-and-pack.sh
```

## Use from another repository

```yaml
jobs:
  metrics:
    runs-on: ubuntu-26.04   # must match a published runner_image in the matrix
    steps:
      - uses: actions/checkout@v4

      - name: Setup libadalang_tools
        uses: sanelli/libadalang_tools-dist@main
        with:
          version: '26.0.0'       # libadalang_tools crate version (asset name)
          release: 'latest'       # or a concrete tag like v1.0
          # runner-image: ubuntu-26.04   # optional; auto-detected on Ubuntu

      - name: Run gnatmetric
        run: gnatmetric --help
```

The action picks the zip for `(version, runner-image, arch)` from the chosen product release.

## Adding another OS / version later

1. Append an object to `matrix.json` `include`.
2. Re-run the release workflow with a product `release_tag`.
3. Consumers request the matching `version` and run on that `runner_image`.
