# Boopify

Animated icons for apps and the web. The free SDKs include 100 icons, nine styles and optional audio. Pick a platform to render a camera and play its shutter animation.

[Browse icons](https://boopify.design/library) · [Developer guides](https://boopify.design/docs) · [License](LICENSE.md)

**Already purchased?** [Connect your creator seat and install selected icons](LICENSED-ICONS.md) without editing the SDK or putting a token in your app.

## SwiftUI

In Xcode, choose **File → Add Package Dependencies**, paste the URL below, select version **0.2.0** and add the **Boopify** product to your app target.

```text
https://github.com/DEIO-INC/boopify-sdk.git
```

```swift
import SwiftUI
import Boopify

struct CameraButton: View {
    var body: some View {
        BopIcon("camera", style: .enamel, size: 44, label: "Take photo")
    }
}
```

[SwiftPM manifest, gestures and additional artwork](SwiftUI.md)

## Jetpack Compose

Add Boopify to the existing `dependencyResolutionManagement.repositories` block in `settings.gradle.kts`. Keep Google and Maven Central for Android dependencies.

```kotlin
maven {
    url = uri("https://boopify.design/maven")
    content { includeGroup("design.boopify") }
}
```

In the app module’s `build.gradle.kts`, add the dependency and sync Gradle.

```kotlin
dependencies {
    implementation("design.boopify:compose:0.2.0")
}
```

```kotlin
import dev.boopify.compose.BopIcon
import dev.boopify.compose.BopStyle

// Inside a @Composable function
BopIcon("camera", style = BopStyle.Enamel, label = "Take photo")
```

[Android requirements and examples](compose/README.md)

## Flutter

Run this in your Flutter app.

```sh
flutter pub add "boopify:{git: {url: https://github.com/DEIO-INC/boopify-sdk.git, ref: '0.2.0', path: flutter}}"
```

```dart
import 'package:boopify/boopify.dart';

const camera = BopIcon('camera', style: BopStyle.enamel, label: 'Take photo');
```

[Flutter setup and asset loading](flutter/README.md)

## JavaScript, React, Vue and React Native

Install the artwork and one renderer in an existing app. These versioned tarballs come directly from Boopify and work with npm’s default settings.

```sh
npm install https://boopify.design/downloads/boopify-icons-0.2.0.tgz https://boopify.design/downloads/boopify-react-0.2.0.tgz
```

```jsx
import { Icon } from "@boopify/react";
import camera from "@boopify/icons/enamel/camera";

export function CameraButton() {
  return <Icon icon={camera} trigger="click" size={44} label="Take photo" />;
}
```

For another renderer, replace `boopify-react` in the install command with `boopify-js`, `boopify-vue` or `boopify-react-native`.

[React](https://boopify.design/docs/react) · [JavaScript](https://boopify.design/docs/js) · [Vue](https://boopify.design/docs/vue) · [React Native](https://boopify.design/docs/react-native)

## CLI and local MCP server

Use Node.js 22.13 or later. Install either or both developer tools in your project.

```sh
npm install -D https://boopify.design/downloads/boopify-cli-0.2.0.tgz https://boopify.design/downloads/boopify-mcp-0.3.0.tgz
npx --no-install boopify info camera
```

The local MCP server defaults to the 100 free icons. For the full library, sign in with an active creator seat and [create an AI agent token](https://boopify.design/account?tab=tools&connection=mcp). Set `BOOPIFY_MCP_TOKEN` in your editor’s environment and launch the installed server with the following command.

```sh
npx --no-install boopify-mcp --creator
```

Follow the [editor setup guide](https://boopify.design/docs/mcp?access=creator) for Codex, Claude Code, Cursor or VS Code. Keep the token value out of chat, settings files and source control. Figma and the CLI use a separate token.

Try asking your agent to find Rocket and preview it in Enamel. Searches, previews and code examples leave your refund window intact. Retrieving a paid SVG, component or native file counts as an export. The first paid file ends the voluntary 14-day refund for the purchase. A creator can approve that first export in Tool access or make it in the inspector. Mandatory rights still apply.

[CLI guide](https://boopify.design/docs/cli) · [MCP guide](https://boopify.design/docs/mcp)

## Licensed projects

The free icons work without signing in. For additional icons, use the [inspector](https://boopify.design/library), CLI or MCP server from your licensed account and keep the exported assets in your app. Never embed a creator token in an app or public repository. The [Boopify license](LICENSE.md) covers the SDKs and artwork.
