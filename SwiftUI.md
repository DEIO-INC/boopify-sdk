# Boopify for SwiftUI

This Swift package targets iOS 15, macOS 12 and visionOS 1 or later with Swift 5.9+. It draws vector paths in SwiftUI Canvas with Core Graphics. There is no web view or network dependency.

## Add it to a project

Add [boopify-sdk](https://github.com/DEIO-INC/boopify-sdk.git) in Xcode and select the Boopify product. If you maintain a SwiftPM manifest, add this to your package dependencies.

```swift
.package(url: "https://github.com/DEIO-INC/boopify-sdk.git", from: "0.2.0")
```

In the target’s dependencies, include `.product(name: "Boopify", package: "boopify-sdk")`. Use the name of a bundled icon without the extension.

```swift
import SwiftUI
import Boopify

struct PhotoButton: View {
  var body: some View {
    BopIcon("camera", style: .duotone, size: 44,
            color: .blue, label: "Take photo")
  }
}
```

Tap the icon to play. For an existing button, use `trigger: .manual`, set an accessible label on the button and change `playKey` after the action. For feedback, control `state` with `.idle`, `.action`, `.pending`, `.success` or `.error`. Set `progress: 0.42` to inspect one silent frame. The animation observes Reduce Motion. Audio is off by default. Enable `sound` only after the user chooses it.

## Artwork and examples

The package includes 100 icons in all nine styles. [Add paid icons to your app](LICENSED-ICONS.md) with the CLI or inspector. The renderer reads the bundle you provide, then falls back to the built-in artwork. The default bundle is `.main`. For resources owned by another SwiftPM target, pass `bundle: .module` in that target.

For the iOS 16+ simulator example, run `xcodegen generate` from `Example/` and open the generated Xcode project. The example uses no signing identity. Run `swift test` from the package root on macOS with the full sample set. See FORMAT.md and TERMS.txt for details.
