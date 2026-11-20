# Vendored Swift packages

These complete upstream source trees preserve resources, examples, tests and
licenses. Only dependency constraints and sibling package wiring in the four package manifests differ
from upstream; `dependency-constraints.patch` records those exact changes.

| Package | Release | Source revision |
| --- | --- | --- |
| [swift-transformers](https://github.com/huggingface/swift-transformers/tree/1.3.5) | 1.3.5 | `48473106a93b2d8dfb114b82f0628ebbb71734e7` |
| [swift-huggingface](https://github.com/huggingface/swift-huggingface/tree/1.0.0) | 1.0.0 | `c30143a4616f3fa994ee3ab3e3464f752845c07c` |
| [mlx-swift](https://github.com/ml-explore/mlx-swift/tree/0.33.0) | 0.33.0 (MLX v0.32.4) | `7ede4fd6d05f63305c1c0ebf4f8c1909a637c574` |

### mlx-swift (ADR-032)

The tree includes its submodules (MLX `36969c094354086e15d2a327a9c50feb20b9cf11`, mlx-c and
metal-cpp) as SwiftPM checked them out. The only change excludes `Source/Cmlx/mlx-generated/metal`
from the `Cmlx` target, so SwiftPM does not need Xcode's Metal compiler. The precompiled GPU
library comes from Apple's `mlx-metal` 0.32.4 release instead:
`mlx_metal-0.32.4-py3-none-macosx_26_0_arm64.whl` (SHA-256
`514df92d41a286895d2564b4b18f4da45096bd7a4a0c47e1042f345ad5a7f936`), member
`mlx/lib/mlx.metallib` (SHA-256 `c6d7a3facb83568f6e4cb2cf4a8c736ee29302571a48343cb9a3a4d1cd3e3893`).
`scripts/tooling.swift mlx-metallib` downloads, verifies and caches it in `.build/mlx-metal`;
`make build`, `make dev` and packaging place it next to the executables. Upgrade mlx-swift and
this library together: MLX loads its kernels by name from the library.

Both upstream packages constrain Swift Crypto below 5.0.0, and Transformers pins
yyjson 0.12.0. The local manifests allow Crypto below 6.0.0 and pin yyjson 0.13.0.
Transformers resolves Hugging Face from the sibling local tree, avoiding mixed
local/remote package identities. Root `Package.resolved` records the selected remote transitive versions. The local
packages retain their upstream identities and public products.

To refresh, check out each immutable upstream revision, copy every tracked file
without its `.git` directory, and apply or update the dependency-only patch.
Compare every copied file with that revision: only `Package.swift` and its
Swift-version manifest should differ in each package. Verify build, tests,
packaging notices and sequential fixture evaluations before committing changes.
The packaging helper includes licenses and notices from these trees alongside
remote SwiftPM checkout notices.
