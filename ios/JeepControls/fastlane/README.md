fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios lint

```sh
[bundle exec] fastlane ios lint
```

Run SwiftLint

### ios beta

```sh
[bundle exec] fastlane ios beta
```

Build the public (login + demo) flavour and upload to TestFlight

### ios screenshots

```sh
[bundle exec] fastlane ios screenshots
```

Capture App Store screenshots (demo mode, no login needed)

### ios metadata

```sh
[bundle exec] fastlane ios metadata
```

Push store listing metadata (description, keywords, URLs)

### ios ship

```sh
[bundle exec] fastlane ios ship
```

Upload metadata + screenshots, attach the latest build and submit for review

### ios release

```sh
[bundle exec] fastlane ios release
```

Submit for App Review (requires a processed TestFlight build)

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
