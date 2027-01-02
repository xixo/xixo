# xixo for iPhone

The iOS app searches your catalog, opens an item, and shows where it lives. It signs in through the
masks that signs people in to your xixo, with no secret in the app.

```sh
brew install xcodegen
cd ios/App && xcodegen generate && open Xixo.xcodeproj
```

Pick a simulator or your iPhone in Xcode and run. The app asks for the address of your xixo, such
as `xixo.example.com`, or `http://xixo.localhost:8180` for the dev stack, and opens masks to sign
you in.

Signing in registers the app with masks through dynamic registration, so masks must allow it. See
[connect an agent](https://docs.xixo.network/guides/connect-an-agent/#allow-dynamic-registration-in-masks),
which turns on the same setting.

## The code

```
Package.swift      the Swift package: XixoKit, XixoUI, and their tests
Sources/XixoKit    the client: finding masks from a xixo address, signing in, the connection, GraphQL
Sources/XixoUI     the SwiftUI screens: connect, catalog and search, an item, the account
Tests/XixoKitTests the client's tests, against a fake transport
App/project.yml    the app target XcodeGen builds the Xcode project from
App/Xixo           the app's entry point, icon, and accent color
```

`XixoKit` builds on [`Masks`](https://github.com/masksrb/masks/tree/main/swift), the masks SDK for
Swift, which does the OAuth work: discovery, registration, PKCE, ID token verification, tokens, the
keychain, and the sign-in sheet. `XixoKit` adds what is xixo's: finding the masks behind a xixo address, the
connection that calls `/graphql` and item content, and the typed operations.

`XixoUI` uses `MasksUI` from the same package for the sign-in and sign-out buttons, the administrator
button, and the account badge. Tokens are tied to a key that stays on the phone when the xixo offers
[passes](https://docs.xixo.network/concepts/security/#passes). An older xixo gets ordinary
tokens, and so does a sign-in at an address other than the xixo's `XIXO_PUBLIC_ORIGIN`.

## Tests

```sh
cd ios && swift test
```

With only the command line tools installed, point `swift test` at the Testing framework they ship:

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

CI runs the tests and builds the app for the simulator on every push.

## Read a crash

The phone app sends its crashes to xixo, where they show on the Health page. Each line of a crash names
a build and an offset, such as `ios/Xixo/6C1F…:in '0x1a2b4'`. The symbols of that build turn it into a
function and a line. Keep them each time you install a build on a phone:

```sh
ios/script/symbols keep <the build's Products folder>
```

They go to `ios/.symbols`, which git ignores. Then read a line, or add more offsets from the same crash:

```sh
ios/script/symbols read "ios/Xixo/6C1F…:in '0x1a2b4'" 0x1a300
```

## Send a build to TestFlight

The script archives the commit you are on and uploads it to App Store Connect. It needs Xcode signed in
to an Apple Developer Program team, and an app record for the bundle ID in App Store Connect.

```sh
DEVELOPMENT_TEAM=<your Apple team ID> ios/script/testflight
```

- The build comes from a clean copy of the commit, so uncommitted changes stay out of it.
- The build number is the number of commits, so each upload has a higher number than the last.
- The symbols of the build go to `ios/.symbols`.

To upload without Xcode's account, sign in with an App Store Connect key. The key needs the Admin
role, which lets Xcode manage the signing certificates.

```sh
DEVELOPMENT_TEAM=<your Apple team ID> \
  APP_STORE_CONNECT_KEY=<path to the .p8 file> \
  APP_STORE_CONNECT_KEY_ID=<the key ID> \
  APP_STORE_CONNECT_ISSUER_ID=<the issuer ID> \
  ios/script/testflight
```

### Upload on each release

The `testflight` job in `.github/workflows/release.yml` runs the script when a server release changes
anything under `ios/`. It reads these from the repository, or from its `testflight` environment:

| Name                          | Kind     | Value                        |
| ----------------------------- | -------- | ---------------------------- |
| `DEVELOPMENT_TEAM`            | Variable | The Apple team ID            |
| `APP_STORE_CONNECT_KEY`       | Secret   | The contents of the .p8 file |
| `APP_STORE_CONNECT_KEY_ID`    | Secret   | The key ID                   |
| `APP_STORE_CONNECT_ISSUER_ID` | Secret   | The issuer ID                |

The job attaches the symbols to the release as `xixo-ios-symbols.zip`. Unzip it in `ios/` to read a
crash from that build.

To upload the current `main` without a release, run the Release workflow by hand and choose
`testflight`.

## The masks dependency

`Package.swift` follows the `main` branch of masks, and `Package.resolved` pins the commit CI builds
with. To move to a newer masks:

```sh
cd ios && swift package update masks
```

To build against the masks checkout beside this one while changing both:

```sh
cd ios && swift package edit masks --path ../../masks
```

`swift package unedit masks` goes back to the pinned commit.
