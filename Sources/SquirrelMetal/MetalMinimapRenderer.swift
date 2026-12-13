import Foundation
import Metal

/// Optional Metal context. The editor does not allocate this during startup.
public final class SquirrelMetalAccelerator {
    public static let shared = SquirrelMetalAccelerator()

    public let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()
    }

    public var deviceName: String {
        device?.name ?? "Apple Silicon GPU"
    }
}
