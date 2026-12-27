import Foundation

public enum RimeKitError: Error, LocalizedError, Equatable, Sendable {
    case invalidInput(String)
    case missingConfig(String)
    case readOnlyExampleMode(String)
    case patchFailed(String)
    case deployFailed(String)
    case recoveryFailed(String)
    case installFailed(String)
    case cancelled
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidInput(let message),
             .missingConfig(let message),
             .readOnlyExampleMode(let message),
             .patchFailed(let message),
             .deployFailed(let message),
             .recoveryFailed(let message),
             .installFailed(let message),
             .ioFailed(let message):
            return message
        case .cancelled:
            return "已取消"
        }
    }
}
