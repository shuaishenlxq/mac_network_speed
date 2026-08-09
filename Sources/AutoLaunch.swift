import Foundation

/// 开机自启管理：LaunchAgent plist + launchctl。
/// 勾选状态 = plist 文件是否存在；开启/关闭分别用 bootstrap / bootout。
@MainActor
final class AutoLaunch {

    private static let label = "local.networkspeed"
    private static let execPath = "/Applications/NetworkSpeed.app/Contents/MacOS/NetworkSpeed"

    private var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/local.networkspeed.plist")
    }

    var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            guard !isEnabled else { return }
            writePlist()
            let domain = "gui/\(getuid())"
            // 已加载则跳过，避免 bootstrap 报 "service already loaded"
            let probe = run("/bin/launchctl", ["print", "\(domain)/\(Self.label)"])
            if probe.status != 0 {
                _ = run("/bin/launchctl", ["bootstrap", domain, plistURL.path])
            }
        } else {
            _ = run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(Self.label)"])
            try? FileManager.default.removeItem(at: plistURL)
        }
    }

    private func writePlist() {
        let dir = plistURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true
        )
        let content = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
          <key>Label</key><string>\(Self.label)</string>
          <key>ProgramArguments</key>
          <array><string>\(Self.execPath)</string></array>
          <key>RunAtLoad</key><true/>
        </dict></plist>
        """
        try? content.write(to: plistURL, atomically: true, encoding: .utf8)
    }

    @discardableResult
    private func run(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            p.waitUntilExit()
        } catch {
            return (1, "")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
