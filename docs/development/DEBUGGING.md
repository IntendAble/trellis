# Debugging

## Logs

Trellis logs through `os.Logger` with subsystem `app.trellis`. In Console.app, filter by `subsystem:app.trellis`, or from a terminal:

```sh
log stream --predicate 'subsystem == "app.trellis"' --level debug
```

Logs never include task titles, notes or category names — only counts, ids where needed, and error types.

## Data location

`~/Library/Application Support/Trellis/Trellis.store` (with `-shm` and `-wal` side files).

To start from an empty store while developing: quit Trellis, then move the `Trellis` folder aside (do not delete it if it holds data you care about). Trellis never resets data on its own.

Preferences live in the app's defaults domain: `defaults read app.trellis.Trellis`.

## Menu bar app tips

- The app has no Dock icon; stop it from Xcode or with `killall Trellis`.
- If the popover does not take keyboard focus, check the manual checklist in [../TESTING.md](../TESTING.md) and ADR 0005.
