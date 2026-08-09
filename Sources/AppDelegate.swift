import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private let renderer = StatusItemView()
    private let monitor = NetMonitor()
    private let autoLaunch = AutoLaunch()
    private var autoLaunchMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // 状态栏项：模板图像方式（避免已废弃的 statusItem.view）
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "local.networkspeed.statusitem" // 记住拖拽后的位置
        if let button = statusItem.button {
            button.imageScaling = .scaleNone
            button.toolTip = "按住 ⌘ 键拖动可调整状态栏位置"
            button.image = renderer.render(up: 0, down: 0)
        }

        // 菜单（模板图像按钮点击自动弹出，无需 mouseDown）
        let menu = NSMenu()
        autoLaunchMenuItem = NSMenuItem(
            title: "开机自启",
            action: #selector(toggleAutoLaunch(_:)),
            keyEquivalent: ""
        )
        autoLaunchMenuItem.target = self
        menu.addItem(autoLaunchMenuItem)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出", action: #selector(quitApp(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        refreshAutoLaunchState()

        // 1 秒定时采样
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        tick() // 首帧仅记录基线，避免闪 0
    }

    private func tick() {
        let (up, down) = monitor.tick()
        if let image = renderer.render(up: up, down: down) {
            statusItem.button?.image = image
        }
    }

    @objc private func toggleAutoLaunch(_ sender: Any?) {
        autoLaunch.setEnabled(!autoLaunch.isEnabled)
        refreshAutoLaunchState()
    }

    private func refreshAutoLaunchState() {
        autoLaunchMenuItem.state = autoLaunch.isEnabled ? .on : .off
    }

    @objc private func quitApp(_ sender: Any?) {
        NSApp.terminate(nil)
    }
}
