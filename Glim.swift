import AppKit
import ServiceManagement
import MetalKit

final class HDRView: MTKView {
    var queue: MTLCommandQueue?

    override func draw(_ dirtyRect: NSRect) {
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue?.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var id: CGDirectDisplayID = 0
    var red = [Float](), green = [Float](), blue = [Float]()
    var samples: UInt32 = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        Timer.scheduledTimer(timeInterval: 0.5, target: self, selector: #selector(update), userInfo: nil, repeats: true)
        update()
    }

    func applicationWillTerminate(_ notification: Notification) { stop() }

    func stop() {
        guard let window else { return }
        CGSetDisplayTransferByTable(id, samples, red, green, blue)
        window.close()
        self.window = nil
    }

    @objc func update() {
        guard let screen = NSScreen.screens.first(where: { CGDisplayIsBuiltin($0.displayID) != 0 }),
              screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1 else { return stop() }
        if screen.displayID != id { stop() }
        if window == nil { start(on: screen) }
        guard window != nil else { return }

        let headroom = Float(screen.maximumExtendedDynamicRangeColorComponentValue)
        let factor = min(1.5, pow(max(headroom, 1), 1 / 2.2))
        let result = CGSetDisplayTransferByTable(id, samples, red.map { $0 * factor },
            green.map { $0 * factor }, blue.map { $0 * factor })
        if result != .success { stop() }
    }

    func start(on screen: NSScreen) {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else { return }
        id = screen.displayID
        let capacity = CGDisplayGammaTableCapacity(id)
        red = Array(repeating: 0, count: Int(capacity))
        green = red
        blue = red
        guard capacity > 0, CGGetDisplayTransferByTable(id, capacity, &red, &green, &blue, &samples) == .success,
              samples > 0 else { return }

        let frame = NSRect(x: screen.frame.minX, y: screen.frame.maxY - 1, width: 1, height: 1)
        let view = HDRView(frame: NSRect(origin: .zero, size: frame.size), device: gpu)
        view.queue = queue
        view.colorPixelFormat = .rgba16Float
        view.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        view.clearColor = MTLClearColor(red: 4, green: 4, blue: 4, alpha: 1)
        view.preferredFramesPerSecond = 5
        (view.layer as? CAMetalLayer)?.wantsExtendedDynamicRangeContent = true
        let overlay = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        overlay.isReleasedWhenClosed = false
        overlay.level = .screenSaver
        overlay.ignoresMouseEvents = true
        overlay.hasShadow = false
        overlay.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        overlay.contentView = view
        overlay.setFrame(frame, display: true)
        overlay.orderFrontRegardless()
        window = overlay
    }
}

if CommandLine.arguments.contains("--enable-login") {
    let login = SMAppService.mainApp
    do {
        if login.status != .enabled && login.status != .requiresApproval { try login.register() }
        NSLog("Login enabled: %d, status: %d", login.status == .enabled ? 1 : 0, login.status.rawValue)
    } catch { NSLog("Login registration failed: %@", error.localizedDescription) }
    exit(login.status == .enabled ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
