# SafeModeRemover

Disables **Sonar Safe Mode** on jailbroken iOS 12 (test device: iPhone 5s, arm64, Sonar 1.1.2). Open-source CLI + package; backs up the original `libsonar.dylib` so you can re-enable or uninstall cleanly.

> Test-device tool. Patching Sonar removes the Safe Mode safety net; if a tweak crashes SpringBoard repeatedly, restore with `safemoderemover disable` or uninstall the package. Use at your own risk.

## What it does

Sonar 1.1.2 checks `isSafeMode()` in `/usr/lib/Sonar/libsonar.dylib` (arm64 slice at `0x16b48`):

```
sub sp, sp, #0x20   ; ff 83 00 d1
...
```

The patched thin arm64 library replaces the function prologue with `mov w0,#0; ret` (`00 00 80 52 c0 03 5f d6`), so Sonar never enters Safe Mode (the "Exit Safemode / Restart" alert never appears). `sonarctl -s` also has no effect after this patch.

The package installs:

- `/usr/bin/safemoderemover` — `enable | disable | status [--no-respring]`
- `/usr/lib/SafeModeRemover/libsonar.dylib.nosafemode` — patched thin arm64 library (Sonar 1.1.2, signed with `ldid -S`)
- `/usr/lib/SafeModeRemover/libsonar.dylib.orig` — original Sonar 1.1.2 fat library (arm64 + arm64e), SHA-256 `da7ffae133e9c6f1cc56fec823b7dbf50d852e8ba44535c18b67445addfa2687` (backup)

Backups are stored at `/var/mobile/Library/SafeModeRemover/libsonar.dylib.orig`.

## Commands

```sh
safemoderemover status
safemoderemover enable          # disable Sonar Safe Mode + respring
safemoderemover disable         # restore original Sonar lib + respring
safemoderemover enable --no-respring
```

Installing the `.deb` runs `safemoderemover enable` automatically. Removing the `.deb` (`dpkg -r com.emir.safemoderemover` / Sileo) restores the original library via `prerm`.

## Manual use without a deb

```sh
# from this repo
./build.sh
scp build/safemoderemover root@<device>:/usr/bin/safemoderemover
scp Resources/libsonar.dylib.nosafemode root@<device>:/usr/lib/SafeModeRemover/libsonar.dylib.nosafemode
scp Resources/libsonar.dylib.orig root@<device>:/usr/lib/SafeModeRemover/libsonar.dylib.orig
ssh root@<device> 'chmod 755 /usr/bin/safemoderemover /usr/lib/SafeModeRemover/libsonar.dylib.nosafemode; safemoderemover enable'
```

## Build the deb (device has dpkg-deb; Mac does not)

```sh
./build.sh
cp build/safemoderemover layout/usr/bin/safemoderemover
# stage layout + DEBIAN and run on device:  dpkg-deb -b <stage> SafeModeRemover.deb
```

## Compatibility

- Sonar **1.1.2** on **arm64** (iPhone 5s / A7 tested). Other Sonar versions may have `isSafeMode` at a different offset; use backups.
- `Depends: com.staturnz.sonar (= 1.1.2)`.
- Reverting: `safemoderemover disable`, or reinstall Sonar.

## License

MIT (see LICENSE). Bundled `libsonar.dylib` binaries are from Sonar by staturnz (version 1.1.2); the patched copy is a modified arm64 slice of that library.
