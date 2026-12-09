# Contributing to Glaze

Thank you for your interest in contributing to **Glaze**! Whether you are fixing a bug, adding a widget, authoring a new theme or backend, or improving documentation, contributions are welcome.

## Ways to Contribute

- **Report bugs:** Open an issue with a clear description, reproduction steps (or a minimal Odin snippet), your OS/backend, and `odin version`.
- **Propose features or API changes:** Open an issue before starting large architectural changes so we can align on the design and keep the API cohesive.
- **Add JSON themes:** Curated open-source themes live in `widgets/themes/` as standalone `.json` files.
- **Add or improve backends:** Modular platform and renderer adapters live in `backends/`.
- **Submit pull requests:** Fork the repository, work on a focused branch, and open a PR against `main`.

## Local Development

Glaze targets the latest Odin release (see the badge in `README.md`).

Run any native desktop example directly:

```sh
odin run examples/color
odin run examples/opengl
```

Check all core packages (native and WebAssembly):

```sh
odin check ui -no-entry-point
odin check ui/canvas -no-entry-point
odin check widgets -no-entry-point
odin check plot -no-entry-point
odin check extensions -no-entry-point
odin check ui -target:js_wasm32 -no-entry-point
odin check widgets -target:js_wasm32 -no-entry-point
```

Build and preview the WebAssembly showcase locally:

```sh
# Linux / macOS
./examples/web/build.sh

# Windows (PowerShell)
./examples/web/build.ps1

# Serve locally
python3 -m http.server 8000 --directory examples/web
```

## Coding & API Conventions

- **Zero platform dependencies in `ui/`:** `ui/`, `ui/canvas/`, `widgets/`, `plot/`, and `extensions/` must compile cleanly on both native desktop targets and `-target:js_wasm32`. Any `core:os` file I/O must be isolated in a minimal `#+build !js` `*_native.odin` helper.
- **Naming:** Exported procedures, types, and struct fields use `PascalCase`. Private helpers and internal fields use `snake_case`.
- **Documentation:** Keep doc comments concise (1 to 2 lines) explaining what a procedure or struct does and any non-obvious behavior.
- **Immediate-mode ergonomics:** Prefer scoped `if` blocks (`deferred_none` / `deferred_out`) and standard `ui.*` interaction queries over parallel state arrays or redundant result structs.
- **Single-file backends:** Keep backend adapters self-contained under `backends/<name>/` exposing `Setup`, `Update`, and `Render` without taking ownership of the host window or main loop.

## Contributing a Theme

Theme files live in `widgets/themes/<name>.json` and are parsed by `widgets.LoadThemeFile` and `widgets.LoadThemeData` (JSON5-compatible, supporting comments and trailing commas):

```json
{
  "name": "My Theme",
  "colors": {
    "background": "#121212",
    "surface": "#1B1B1B",
    "text": "#F2F2F2",
    "accent": "#5B8CFF"
  },
  "metrics": {
    "radius": 6,
    "gap": 8,
    "font_size": 16
  },
  "pad": [12, 8],
  "widgets": {
    "button": { "radius": 8 },
    "tabbar": { "indicator_edge": "top" }
  }
}
```

- Only base `"colors"` are required; omitted semantic tokens (`surface_hovered`, `border`, `muted`, `focus`, etc.) derive automatically for both dark and light palettes.
- Both `plot` and `extensions` synchronize automatically when `widgets.SetTheme` is called.
- Test your theme in both `examples/web` (across Widgets, Plotting, and Extensions tabs) before submitting.

## Pull Request Checklist

- Verify native checks and the `js_wasm32` build pass with zero warnings or errors.
- Keep commits focused and follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat(widgets): ...`, `fix(ui): ...`, `docs: ...`).
- Do not commit compiled build artifacts (`*.exe`, `*.wasm`, `examples/web/odin.js`).

## License

By contributing to Glaze, you agree that your contributions will be licensed under the [MIT License](LICENSE).
