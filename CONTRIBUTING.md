# Contributing to ChooChoo

Bug reports, feature suggestions and pull requests are welcome. Check
[GitHub Issues](https://github.com/sebastian-x86/choochoo/issues) before
starting work or reporting a problem. For bugs, include the addon version,
WoW client version, steps to reproduce, and any relevant error messages.

## Development setup

- ChooChoo targets WoW Forever 1.60.1 (Interface 16001).
- Embedded libraries are listed in `.pkgmeta` and are fetched by the packager.
  For local testing, place them in `Libs/`; this directory is ignored by Git.
- The packaged addon ZIP contains the libraries; GitHub's generated source
  archives do not.
- `scripts/deploy.sh` copies the addon to the local WoW Forever AddOns folder.
  Set `WOW_ADDONS` to override the destination. The script uses `rsync --delete`
  in the destination's `ChooChoo` folder.
- `tools/FollowTest` is a separate probe addon for checking client APIs; it is
  not included in the release package.

## Tests and changes

Run the Lua 5.1 mock tests and luacheck from the project root:

```sh
lua5.1 tests/behavior.lua
lua5.1 tests/options.lua
luacheck -q .
```

The mocks do not replace testing in WoW. Describe any in-game tests performed
in the pull request. Open a pull request from a branch rather than pushing
directly to `main`; GitHub Actions runs the tests and lint on each change.

The train textures in `Media/*.tga` are generated with
`python3 scripts/make_media.py`, without external Python dependencies.

## Packaging and releases

Release verification and remaining checks are tracked in
[issue #9](https://github.com/sebastian-x86/choochoo/issues/9). A manual run of
the **Package and release** GitHub Actions workflow creates a test ZIP artifact
without uploading it.

Pushing an annotated version tag such as `0.1.0-beta` triggers a CurseForge
upload after the tests pass. The packager replaces `@project-version@` with the
tag. The upload requires the repository Actions secret `CF_API_KEY`; never
commit tokens or `.env` files.

ChooChoo's own source and generated media use GPL-3.0-only. Embedded libraries
have their own terms; see the license notice in [README.md](README.md).
