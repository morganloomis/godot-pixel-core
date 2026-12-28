# godot-pixel-core
Core functions for pre-rendered sprite based games

## Publishing

Consuming projects include the addon as a git submodule that follows the `addon-dist` branch, which holds only the contents of `addons/godot-pixel-core/`.

The [Publish addon](.github/workflows/publish-addon.yml) workflow keeps that branch current. When a push to `main` changes anything under `addons/godot-pixel-core/`, it commits that folder to `addon-dist`. If the branch already matches, it does nothing. It can also be started by hand from the repository's Actions tab.

Don't commit to `addon-dist` directly: the next publish replaces its contents with `main`'s.

`tools/publish-addon.ps1` does the same from a local checkout of `main`, as a fallback; it pushes `main` first. It only touches a consuming project when given one with `-Consumer <path>`, where it moves the submodule to the new commit and commits that. Leave it out for a project that updates its own submodule automatically.
