import Foundation

/// Whether this build requires the user to sign in with their own Uconnect
/// account. Lives in Shared/ because the data layer (compiled into the widget
/// too) needs to know whether it should call Stellantis directly.
///
/// Personal builds talk to the owner's backend and stay unchanged. The public
/// build is compiled with `-D REQUIRE_LOGIN`.
enum LoginGate {
    #if REQUIRE_LOGIN
    static let required = true
    #else
    static let required = false
    #endif
}
