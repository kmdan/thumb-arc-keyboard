# Thumb Arc keyboard

A split thumb keyboard for iPad with Hungarian layouts. Each half can be bent, moved by its blue dot, or placed by
sweeping both thumbs at once.

- `Shared/` key layouts, geometry, and the keyboard view
- `Keyboard/` the iPadOS keyboard extension
- `App/` the small app that carries it
- `Tests/`, `UITests/` run on every push, on a simulated iPad

Every push to `main` builds `ThumbArc.ipa`, which is attached to the
[latest release](https://github.com/kmdan/thumb-arc-keyboard/releases/latest). The file is unsigned, so it has to be
installed with a tool that signs it, such as SideStore.
