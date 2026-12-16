import Foundation


enum Installer {
    static func removeQuarantine(at url: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        process.arguments = ["-dr", "com.apple.quarantine", url.path]
        try? process.run()
        process.waitUntilExit()
    }

    static func extractArchive(_ archive: URL, to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, destination.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdaterError.archive("Failed to extract archive")
        }
    }

    /// Exit status the install script uses when sudo succeeded but the copy itself failed.
    static let installScriptFailureStatus: Int32 = 70

    /// Shell script that copies the new bundle next to the destination and only swaps it in
    /// once the copy succeeded, so a failed copy never deletes the installed app.
    private static func installScript(from source: URL, to destination: URL) -> String {
        let token = UUID().uuidString
        let newPath = destination.path + ".new-" + token
        let oldPath = destination.path + ".old-" + token
        return """
        set -uo pipefail
        mkdir -p "\(destination.deletingLastPathComponent().path)" || exit \(installScriptFailureStatus)
        rm -rf "\(newPath)"
        if ! /usr/bin/ditto --rsrc --preserveHFSCompression "\(source.path)" "\(newPath)"; then
          rm -rf "\(newPath)"
          exit \(installScriptFailureStatus)
        fi
        had_old=0
        if [ -e "\(destination.path)" ]; then
          if ! mv "\(destination.path)" "\(oldPath)"; then
            rm -rf "\(newPath)"
            exit \(installScriptFailureStatus)
          fi
          had_old=1
        fi
        if ! mv "\(newPath)" "\(destination.path)"; then
          if [ "$had_old" = 1 ]; then mv "\(oldPath)" "\(destination.path)"; fi
          rm -rf "\(newPath)"
          exit \(installScriptFailureStatus)
        fi
        if [ "$had_old" = 1 ]; then rm -rf "\(oldPath)"; fi
        exit 0
        """
    }

    static func copyBundle(from source: URL, to destination: URL, requireSudo: Bool) throws {
        if requireSudo {
            let script = installScript(from: source, to: destination)
            guard let data = script.data(using: .utf8) else {
                throw UpdaterError.install("Unable to prepare install script")
            }
            let tempURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString).appendingPathExtension("sh")
            try data.write(to: tempURL)
            defer { try? FileManager.default.removeItem(at: tempURL) }
            try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: tempURL.path)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
            process.arguments = ["/bin/bash", tempURL.path]
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw UpdaterError.install("Administrator install failed")
            }
        } else {
            let fm = FileManager.default
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            let token = UUID().uuidString
            let newURL = URL(fileURLWithPath: destination.path + ".new-" + token)
            let oldURL = URL(fileURLWithPath: destination.path + ".old-" + token)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["--rsrc", "--preserveHFSCompression", source.path, newURL.path]
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                try? fm.removeItem(at: newURL)
                throw UpdaterError.install("Installation failed")
            }
            // Only replace the existing bundle once the new copy is complete.
            let hadOld = fm.fileExists(atPath: destination.path)
            if hadOld {
                do {
                    try fm.moveItem(at: destination, to: oldURL)
                } catch {
                    try? fm.removeItem(at: newURL)
                    throw error
                }
            }
            do {
                try fm.moveItem(at: newURL, to: destination)
            } catch {
                if hadOld {
                    try? fm.moveItem(at: oldURL, to: destination)
                }
                try? fm.removeItem(at: newURL)
                throw error
            }
            if hadOld {
                try? fm.removeItem(at: oldURL)
            }
        }
    }

    static func copyBundleWithPassword(from source: URL, to destination: URL, password: String) throws {
        let script = installScript(from: source, to: destination)
        guard let data = script.data(using: .utf8) else {
            throw UpdaterError.install("Unable to prepare install script")
        }
        let tempScript = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString).appendingPathExtension("sh")
        try data.write(to: tempScript)
        defer { try? FileManager.default.removeItem(at: tempScript) }
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: tempScript.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-S", "-k", "-p", "", "/bin/bash", tempScript.path]
        let inputPipe = Pipe()
        process.standardInput = inputPipe
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        if let data = (password + "\n").data(using: .utf8) {
            inputPipe.fileHandleForWriting.write(data)
        }
        inputPipe.fileHandleForWriting.closeFile()
        process.waitUntilExit()
        if process.terminationStatus == installScriptFailureStatus {
            // sudo accepted the password; the copy itself failed.
            throw UpdaterError.installScriptFailed("Administrator install failed: could not copy the new app bundle")
        }
        guard process.terminationStatus == 0 else {
            throw UpdaterError.install("Administrator install failed")
        }
    }
}
