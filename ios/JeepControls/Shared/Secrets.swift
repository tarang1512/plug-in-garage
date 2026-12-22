// Removed 2026-12-21: dead code. The app reads credentials live from the
// Uconnect login flow (JeepAuth) and stores them in the Keychain. ProcessInfo
// env-var probing is unused and the previous hard-coded template risked a
// stray real credential being checked in. See git history if you need it.
