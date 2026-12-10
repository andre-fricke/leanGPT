import Foundation

enum CapturePolicy {
    static func selectDisplay(preferred: UInt32?, available: [UInt32], fallback: UInt32) -> UInt32? {
        if let preferred, available.contains(preferred) { return preferred }
        if available.contains(fallback) { return fallback }
        return available.first
    }

    static func outputSize(width: Int, height: Int) -> (width: Int, height: Int) {
        let scale = min(1.0, 2560.0 / Double(max(1, max(width, height))))
        return (max(1, Int(Double(width) * scale)), max(1, Int(Double(height) * scale)))
    }
}
