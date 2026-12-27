# Microsoft Store package

The Store version is an MSIX package, because the Store signs MSIX packages
itself. An `.exe` installer would need a paid code-signing certificate.

It is built with `JWF_STORE_BUILD=true`, which turns off the website update
check: the Store delivers updates, and the website's installer would add a
second copy of the app.

## Before the first build

1. Reserve the name "JW Fusion" in Partner Center (New product, MSIX).
2. Copy three values from the product's identity page: package identity name,
   publisher (`CN=...`) and publisher display name. They must match exactly.
3. On the Windows build PC: `dart pub global activate msix`

## Build

Copy `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` from Visual
Studio's x64 redist folder into `build\windows\x64\runner\Release` after the
first command. The app won't open without them on PCs that lack the runtime.

```
flutter build windows --release --dart-define=JWF_STORE_BUILD=true

dart pub global run msix:create --store --build-windows false ^
  --display-name "JW Fusion" ^
  --identity-name "<package identity name>" ^
  --publisher "<CN=...>" ^
  --publisher-display-name "<publisher display name>" ^
  --version 1.4.2.0 ^
  --logo-path jwfusion.png
```

## Version number

The Store refuses package versions that start with 0 or don't end in 0, so
app version 0.4.2 is packaged as 1.4.2.0. The app still shows 0.4.2 in
Settings. Every upload needs a higher number.

## Check before submitting

- Install the package on a test PC, then merge, save and explore a backup.
- Settings doesn't mention checking jwfusion.org.
- Upgrade from an older Store version and confirm the settings are kept.
