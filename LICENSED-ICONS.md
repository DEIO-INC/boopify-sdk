# Use icons from a purchase

Your existing purchase works with the public SDKs. Install the [SDK for your platform](README.md) once. Each includes the same 100 free icons. Your paid icons live in the app project, so an SDK upgrade keeps the selection intact.

## Connect a creator

1. Sign in to [Boopify](https://boopify.design/account) with the address used at checkout. For team access, accept the invitation using the invited address. You need an active creator seat to export.
2. Open [Tool access](https://boopify.design/account?tab=tools) and create a personal token for the CLI.
3. Keep it in a local secret manager or in `BOOPIFY_TOKEN` for your terminal session. Never put it in app configuration, source control or a chat. Use Node.js 22.13 or later.

In Bash or Zsh, this reads the token without displaying it or saving it in the command history. Paste the token and press Return.

```sh
read -rs BOOPIFY_TOKEN && export BOOPIFY_TOKEN
```

## Add Rocket to a private app

Start in your app’s project root. Pick the command for your platform. The first run checks access and shows the destination without exporting. You can replace `rocket` with one or more icon names, such as `rocket satellite`.

**SwiftUI in Xcode**

```sh
npx --yes --package=https://boopify.design/downloads/boopify-cli-0.2.0.tgz boopify add rocket --framework swift --dir boopify --dry-run
```

**Swift Package Manager**

```sh
npx --yes --package=https://boopify.design/downloads/boopify-cli-0.2.0.tgz boopify add rocket --framework swift --dir Sources/MyApp/Resources/boopify --dry-run
```

**Android with Gradle**

```sh
npx --yes --package=https://boopify.design/downloads/boopify-cli-0.2.0.tgz boopify add rocket --framework kotlin --dir app/src/main/assets/boopify --dry-run
```

**Flutter**

```sh
npx --yes --package=https://boopify.design/downloads/boopify-cli-0.2.0.tgz boopify add rocket --framework flutter --dir assets/boopify --dry-run
```

**Before exporting**, a first paid export by any creator ends the purchase’s voluntary 14-day change-of-mind refund window. Mandatory rights still apply. Review the [license and refunds](LICENSE.md) first.

When ready, remove `--dry-run` and run the command again. If the CLI asks for confirmation and you agree, add `--accept-first-export` to that command once. Each `.bop` file contains nine styles, motion and the action sound. Use `unset BOOPIFY_TOKEN` when finished.

## Load the icon

- **Xcode** — Add the generated `boopify` folder to your app target’s Copy Bundle Resources as a folder reference once. Use `BopIcon("rocket", style: .enamel, label: "Launch")`.
- **SwiftPM** — Replace `MyApp` with your target name. Add `resources: [.copy("Resources/boopify")]` to that target once. Use `BopIcon("rocket", style: .enamel, label: "Launch", bundle: .module)` in the target that owns those resources.
- **Android** — Adjust `app` if your module has another name. Gradle merges the app assets when it builds. Use `BopIcon("rocket", style = BopStyle.Enamel, label = "Launch")`.
- **Flutter** — Register `assets/boopify/` once in your [app’s pubspec](flutter/README.md#install). Use `const BopIcon('rocket', style: BopStyle.enamel, label: 'Launch')`.

Rebuild the app after adding assets. Your users can render them offline without signing in. Repeat the export only for new or updated artwork. Existing files are preserved by default. Inspect a dry run before using `--force` for updates.

If you prefer to skip Node, select **Native artwork** in the [icon inspector](https://boopify.design/library) and save the `.bop` file to the same destination. Keep paid source files private. See [client handoff and sharing](LICENSE.md#client-handoff) for the terms.
