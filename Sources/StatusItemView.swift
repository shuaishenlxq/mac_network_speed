import AppKit

/// 状态栏内容渲染器：将两行文本（↑ 上传 / ↓ 下载）绘制为模板 NSImage。
/// 模板图像由系统按菜单栏前景色渲染，天然适配深浅色与毛玻璃；透明背景。
@MainActor
final class StatusItemView {

    private static let fontSize: CGFloat = 9
    private static let hPadding: CGFloat = 3

    private let font = NSFont.monospacedDigitSystemFont(ofSize: StatusItemView.fontSize, weight: .regular)
    private var lastUp = ""
    private var lastDown = ""

    /// 文本变化时返回新图像；未变化返回 nil（避免无谓重绘）。
    func render(up: UInt64, down: UInt64) -> NSImage? {
        let upStr = "↑" + NetMonitor.format(up)
        let downStr = "↓" + NetMonitor.format(down)
        guard upStr != lastUp || downStr != lastDown else { return nil }
        lastUp = upStr
        lastDown = downStr

        let width = max(measure(upStr), measure(downStr))
        let height = NSStatusBar.system.thickness

        // 局部捕获，避免 drawingHandler 闭包访问 MainActor 隔离状态
        let f = font
        let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { _ in
            // 模板图：黑色仅作 alpha 蒙版，前景色由系统按外观决定
            let attrs: [NSAttributedString.Key: Any] = [
                .font: f,
                .foregroundColor: NSColor.black
            ]
            upStr.draw(at: NSPoint(x: Self.hPadding, y: 1), withAttributes: attrs)
            downStr.draw(at: NSPoint(x: Self.hPadding, y: 12), withAttributes: attrs)
            return true
        }
        image.isTemplate = true
        return image
    }

    private func measure(_ s: String) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: font]).width
            + Self.hPadding * 2
    }
}
