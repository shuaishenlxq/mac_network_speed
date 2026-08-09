import Darwin
import Foundation

/// 网络流量采样与速率计算。
///
/// 数据源选择（重要）：
/// - `getifaddrs().ifa_data`：32 位计数器，4GB 即回绕，不可用。
/// - `sysctl(NET_RT_IFLIST2)`：结构为 if_data64，但对第三方程序存在
///   已知内核缺陷（rdar://106029568），字节计数在 4GiB 处截断回绕。
/// - `sysctl net.link.generic.ifdata.<ifindex>.general`（IFMIB_IFDATA）：
///   ifmd_data 为 64 位 if_data64，无截断、无 1KiB 批次化，与 netstat 一致。
///   本实现采用该数据源。
@MainActor
final class NetMonitor {

    private var prev: [String: (rx: UInt64, tx: UInt64)] = [:]
    private var prevTime: TimeInterval = 0

    // IFMIB 常量（macOS: CTL_NET=4, PF_LINK=18）
    private static let CTL_NET: Int32 = 4
    private static let PF_LINK: Int32 = 18
    private static let NETLINK_GENERIC: Int32 = 0
    private static let IFMIB_SYSTEM: Int32 = 1
    private static let IFMIB_IFCOUNT: Int32 = 1
    private static let IFMIB_IFDATA: Int32 = 2
    private static let IFDATA_GENERAL: Int32 = 1

    /// 获取全部接口的字节计数快照 [接口名: (收, 发)]
    func snapshot() -> [String: (rx: UInt64, tx: UInt64)] {
        // 1. 接口总数 net.link.generic.system.ifcount
        var mibCount: [Int32] = [Self.CTL_NET, Self.PF_LINK, Self.NETLINK_GENERIC,
                                 Self.IFMIB_SYSTEM, Self.IFMIB_IFCOUNT]
        var len: size_t = 0
        guard sysctl(&mibCount, 5, nil, &len, nil, 0) == 0 else { return [:] }
        var count: Int32 = 0
        var l = len
        guard sysctl(&mibCount, 5, &count, &l, nil, 0) == 0 else { return [:] }

        // 2. 逐接口读取 net.link.generic.ifdata.<row>.general
        var out: [String: (rx: UInt64, tx: UInt64)] = [:]
        for row in 1...Int(count) {
            var mib: [Int32] = [Self.CTL_NET, Self.PF_LINK, Self.NETLINK_GENERIC,
                                Self.IFMIB_IFDATA, Int32(row), Self.IFDATA_GENERAL]
            var l2: size_t = 0
            errno = 0
            guard sysctl(&mib, 6, nil, &l2, nil, 0) == 0,
                  l2 >= MemoryLayout<ifmibdata>.size else { continue }
            var buf = [UInt8](repeating: 0, count: l2)
            guard sysctl(&mib, 6, &buf, &l2, nil, 0) == 0 else { continue }

            let d = buf.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: 0, as: ifmibdata.self)
            }
            // ifmd_name 为 C 定长字符数组，提取为字符串
            var nameBytes = [UInt8](repeating: 0, count: 16)
            withUnsafeBytes(of: d.ifmd_name) { raw in
                for j in 0..<16 {
                    nameBytes[j] = raw.loadUnaligned(fromByteOffset: j, as: UInt8.self)
                }
            }
            let name = String(decoding: nameBytes, as: UTF8.self)
                .split(separator: "\0").first.map(String.init) ?? ""
            guard !name.isEmpty else { continue }
            out[name] = (d.ifmd_data.ifi_ibytes, d.ifmd_data.ifi_obytes)
        }
        return out
    }

    /// 一次 1 秒采样，返回 (上行 B/s, 下行 B/s)。首帧仅记录基线。
    func tick() -> (up: UInt64, down: UInt64) {
        let now = ProcessInfo.processInfo.systemUptime
        let cur = snapshot()
        defer { prev = cur; prevTime = now }
        guard prevTime > 0 else { return (0, 0) }
        let dt = now - prevTime
        guard dt > 0.1 else { return (0, 0) }

        var up: UInt64 = 0
        var down: UInt64 = 0
        for (name, c) in cur where name != "lo0" {
            if let p = prev[name] {
                up += c.tx &- p.tx
                down += c.rx &- p.rx
            }
        }
        return (UInt64(Double(up) / dt), UInt64(Double(down) / dt))
    }

    /// 速率格式化：B/s → K/s → M/s → G/s（1024 进制，1 位小数，紧凑无空格）
    static func format(_ bytesPerSec: UInt64) -> String {
        let b = Double(bytesPerSec)
        if b < 1024 { return String(format: "%.0fB/s", b) }
        let k = b / 1024
        if k < 1024 { return String(format: "%.1fK/s", k) }
        let m = k / 1024
        if m < 1024 { return String(format: "%.1fM/s", m) }
        return String(format: "%.2fG/s", m / 1024)
    }
}
