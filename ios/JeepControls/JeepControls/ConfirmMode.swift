import Foundation

/// Build-flavour switch.
///
/// The same source produces two apps:
///  * normal build  -> controls fire immediately
///  * SAFE_CONFIRM  -> every control asks for confirmation first
///                     (for the family driver who taps by accident)
///
/// Enabled at build time with:
///   xcodebuild ... SWIFT_ACTIVE_COMPILATION_CONDITIONS="SAFE_CONFIRM"
enum BuildFlavor {
    #if SAFE_CONFIRM
    static let requiresConfirmation = true
    static let label = "safe mode"
    #else
    static let requiresConfirmation = false
    static let label = ""
    #endif
}
