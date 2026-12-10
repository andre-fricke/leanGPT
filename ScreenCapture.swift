import AppKit
import ScreenCaptureKit

enum ScreenCapture {
    static func capture(preferredDisplayID: CGDirectDisplayID?) async throws -> Data {
        guard #available(macOS 14.0, *) else {
            throw OverlayError.failed("Bildschirmaufnahmen benötigen macOS 14 oder neuer.")
        }
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        } catch {
            throw OverlayError.failed("Bildschirmaufnahme erlauben: System Settings → Privacy & Security → Screen & System Audio Recording → leanGPT. Danach die App ggf. neu starten.")
        }
        guard let selectedID = CapturePolicy.selectDisplay(preferred: preferredDisplayID,
                available: content.displays.map(\.displayID), fallback: CGMainDisplayID()),
              let display = content.displays.first(where: { $0.displayID == selectedID }) else {
            throw OverlayError.failed("Kein Bildschirm für die Aufnahme verfügbar.")
        }
        // Keep the floating chat from covering the content the user wants to discuss.
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        let config = SCStreamConfiguration()
        let size = CapturePolicy.outputSize(width: display.width, height: display.height)
        config.width = size.width
        config.height = size.height
        config.showsCursor = false
        config.capturesAudio = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw OverlayError.failed("Bildschirmaufnahme konnte nicht erstellt werden.")
        }
        return png
    }
}
