import ToolSupport
import Foundation

/// ADR-032: MLX's GPU library comes precompiled from Apple's official `mlx-metal`
/// release that matches the vendored mlx-swift (MLX v0.32.4). It is downloaded once,
/// verified, cached under `.build/mlx-metal`, and copied next to executables.
extension Tools {
    static let mlxMetalWheel = (
        url: "https://files.pythonhosted.org/packages/2a/d6/4340ed6e184f71693d7f531c9ae55d677451351245760d71f8dd714dcbe5/mlx_metal-0.32.4-py3-none-macosx_26_0_arm64.whl",
        sha256: "514df92d41a286895d2564b4b18f4da45096bd7a4a0c47e1042f345ad5a7f936",
        member: "mlx/lib/mlx.metallib",
        librarySHA256: "c6d7a3facb83568f6e4cb2cf4a8c736ee29302571a48343cb9a3a4d1cd3e3893")

    /// `mlx-metallib DIR...`: ensures a verified `mlx.metallib` in every directory.
    func mlxMetallib(_ args: [String]) throws {
        try require(!args.isEmpty, "usage: mlx-metallib DIRECTORY...")
        let library = try verifiedMetallib()
        let size = (try? fm.attributesOfItem(atPath: library.path)[.size] as? Int) ?? nil
        for directory in args {
            let destination = path(directory).appendingPathComponent("mlx.metallib")
            // The cache is verified; a destination copied from it is recognised by size without re-hashing 214 MB.
            if let size, (try? fm.attributesOfItem(atPath: destination.path)[.size] as? Int) == size { continue }
            try? fm.removeItem(at: destination)
            try copy(library, destination)
            print("==> Placed verified mlx.metallib in \(directory)")
        }
    }

    func verifiedMetallib() throws -> URL {
        let spec = Self.mlxMetalWheel
        let cache = path(".build/mlx-metal"), library = cache.appendingPathComponent("mlx.metallib")
        let stamp = cache.appendingPathComponent("mlx.metallib.verified")
        // "checksum size", written after a successful check; it avoids re-hashing 214 MB on every
        // build, and any size change makes the stamp stale so the file is verified again.
        func stampValue() -> String? {
            ((try? fm.attributesOfItem(atPath: library.path)[.size]) as? Int).map { "\(spec.librarySHA256) \($0)" }
        }
        if let current = stampValue(), (try? String(contentsOf: stamp, encoding: .utf8)) == current { return library }
        if fm.fileExists(atPath: library.path), try hash(library) == spec.librarySHA256 {
            try stampValue()?.write(to: stamp, atomically: true, encoding: .utf8)
            return library
        }
        try mkdir(cache)
        let wheel = cache.appendingPathComponent(URL(string: spec.url)!.lastPathComponent)
        if !fm.fileExists(atPath: wheel.path) || (try? hash(wheel)) != spec.sha256 {
            print("==> Downloading MLX GPU library (mlx-metal 0.32.4, 78 MB)...")
            try? fm.removeItem(at: wheel)
            try run(["curl", "--fail", "--location", "--retry", "3", "--silent", "--show-error", "--output", wheel.path, spec.url])
        }
        try require(try hash(wheel) == spec.sha256, "mlx-metal package checksum mismatch: \(wheel.path)")
        let extracted = cache.appendingPathComponent("extract")
        try? fm.removeItem(at: extracted)
        try run(["unzip", "-q", "-o", wheel.path, spec.member, "-d", extracted.path])
        let member = extracted.appendingPathComponent(spec.member)
        try require(try hash(member) == spec.librarySHA256, "mlx.metallib checksum mismatch in \(wheel.lastPathComponent)")
        try? fm.removeItem(at: library)
        try fm.moveItem(at: member, to: library)
        try stampValue()?.write(to: stamp, atomically: true, encoding: .utf8)
        try? fm.removeItem(at: extracted)
        return library
    }
}
