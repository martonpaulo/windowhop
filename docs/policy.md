# WindowHop identity and policy

The recorded decisions; `AGENTS.md` names this page as its policy file. Scripts read these lines
by name, so a line keeps its name.

## Project identity and policy

- Display name: `WindowHop`
- Code name: `WindowHop`
- Slug: `windowhop`
- Identifier name: `windowhop`
- Icon: `site/apple-touch-icon.png`, made from `Support/AppIcon.icon`, the one source of the app icon
- Benefit-first description: Go straight to the window you want. See every open window with ⌘Tab
  and pick the exact one. Free for Mac, open source, no tracking (Decided on
  [#204](https://github.com/martonpaulo/windowhop/issues/204)).
- Repository: `martonpaulo/windowhop` (public)
- Public identifiers: bundle identifier `com.martonpaulo.windowhop` (Decided on [#43](https://github.com/martonpaulo/windowhop/issues/43); the
  previous identifier survives only in `LegacyDomainMigration` and its frozen row of `product.json`); SwiftPM package, executable
  target, and app name `WindowHop`; library targets `WindowHopKit` (pure rules) and
  the Mac modules [architecture.md](architecture.md) lists
- Landing page: <https://windowhop.martonpaulo.com/> (custom domain in `site/CNAME`),
  published from `site/` by `.github/workflows/deploy.yml`. It lives in this repository;
  there is no separate site repo. `docs/` holds developer documentation and is never published.
- Minimum system: macOS 26.0, raised only by the owner (Decided on [#201](https://github.com/martonpaulo/windowhop/issues/201)),
  on Apple silicon and Intel (Decided on [#212](https://github.com/martonpaulo/windowhop/issues/212));
  [patterns.md](patterns.md#hard-rules) names the check.
- License: `GPL-3.0-only`, with AltTab attribution recorded in `UPSTREAM.md`
- Copyright: two lines, `© 2026 Marton Paulo. Licensed under GPL-3.0.` then
  `Originally based on AltTab by lwouis and contributors.` (Decided on [#153](https://github.com/martonpaulo/windowhop/issues/153);
  `NSHumanReadableCopyright` in `Support/Info.plist` is the canonical string). Settings ›
  About credits the developer only through that copyright line, in its footer, with no
  separate header credit (Decided on [#132](https://github.com/martonpaulo/windowhop/issues/132), superseding the header credit of [#123](https://github.com/martonpaulo/windowhop/issues/123)), and keeps
  the AltTab credit as text, without a link to the AltTab repository (Decided on [#123](https://github.com/martonpaulo/windowhop/issues/123)).
- Development language: English.
- Product copy: English only, in `Support/Localizable.xcstrings`, read through
  `String(localized:)` (SwiftUI literals resolve through the same table). The catalog is
  generated from the sources by `make strings`: never edit it by hand. `scripts/package-app.sh`
  compiles it into the app, and no compiled table is committed (Decided on [#161](https://github.com/martonpaulo/windowhop/issues/161)). There is no
  second language; adding one is a migration, not an incidental change (Decided on [#39](https://github.com/martonpaulo/windowhop/issues/39)).
- Browser engine families: Chromium and WebKit for the website. `docs/website.md` owns
  the validation procedure and the distinction between static CI and browser checks.
- Agent guidance: two entrypoints. `AGENTS.md` is the one real file, which Codex reads
  directly; `CLAUDE.md` is a symlink to it for Claude.
- Branch policy: work directly on `main`. Use a branch and pull request only when the user
  asks for one; Dependabot PRs still merge through GitHub.
- Commit policy: automatic. When a task is complete and its validation has passed, commit it
  without being asked — Conventional Commits, one commit per concern, diff inspected first.
  Do not commit a task that is unfinished, unvalidated, or failing.
- Gate: `make check`
- Gates on CI: `gate` by `.github/workflows/validate.yml`, which runs `make check` in two halves, so `land.py finish` leaves the gate to that run and the issue closes only on it green. Linux runs the half that needs no Mac (`make check-portable`: `make validate` for every push in the `validate` job, the lint and the Kit's tests for a Swift change in the `kit` job) and a hosted macOS runner the rest (`make check-mac` in the `build-and-test` job, for a change it can observe). The Mac keeps signing, notarization and checks in the owner's apps ([#176](https://github.com/martonpaulo/windowhop/issues/176), [#191](https://github.com/martonpaulo/windowhop/issues/191)).
- Push policy: automatic. Push to `origin/main` right after creating those commits. `main` drives CI and the Pages deploy, so never push a red or unvalidated tree, and never force-push. A cloud session never pushes `main`: it lands by pull request, as `Cloud landing` says.
- Cloud setup command: `bash scripts/cloud-setup.sh`
- Cloud hand-off: on (owner, 2026-11-28): a cloud session also delivers the `[cloud]` Tasks of a split issue, on `cloud/<issue>` when it cannot push `main`.
- Product versioning: SemVer `MAJOR.MINOR.PATCH`. The canonical source is
  `CFBundleShortVersionString` in `Support/Info.plist`; `CFBundleVersion` is derived as
  `MAJOR*10000 + MINOR*100 + PATCH`. Version increments are **not** automatic: they happen
  only during an explicitly requested release, together with the `CHANGELOG.md` entry, the
  `vX.Y.Z` tag, the appcast entry, and the published artifacts. Finishing a feature never
  bumps a version.
- Cloud landing: pull request
- Rule questions: on
- Merge policy: merge commits only, every commit of the branch preserved. Never squash.
- Commit subject: a commit made for an issue ends with `(#<issue number>)`.
- Delete branches after merge: enabled on GitHub.
- Default-branch approving review: not required under the direct-to-`main` policy.
  Do not add a pull-request-only protection rule without reopening that policy.
- Default-branch required status check: none. `main` has no branch protection and no
  ruleset, because commits land on it directly; the gate is `make check` (build, lint, test,
  validate, strings-check), which `Validate` runs on `main` right after each push (`Gates on CI` above).
- Secret protection: GitHub secret scanning and push protection enabled. These are
  backstops, not substitutes for inspecting the exact publication payload.
- Release, signing, and secret-storage policy: direct download, outside the Mac App Store.
  No field below is secret.
  - Channel and artifacts: GitHub Releases. Each release publishes
    `WindowHop-<version>.dmg` (canonical; the landing page links it),
    `WindowHop-<version>-Installer.zip` (the DMG with its Finder icon preserved), and
    `WindowHop-<version>.zip` (Sparkle's signed update archive).
  - Signing identity: `Developer ID Application: Marton Paulo (TBN79KU9ML)`, one stable
    identity, checked against `Support/ReleaseCertificate.cer`.
  - Team ID: `TBN79KU9ML`.
  - Bundle identifier: `com.martonpaulo.windowhop`; the embedded Sparkle bundles are verified
    to be signed by the same team.
  - Build and package command: `scripts/package-app.sh` (the `.app` and the update ZIP), then
    `scripts/make-dmg.sh`; `scripts/verify-release-identity.sh` checks the result.
  - Entitlements and hardened runtime: no entitlements file (the stable empty set); hardened
    runtime on for every Developer ID signature.
  - Keychain profile: `skd-notary`, for local rehearsals only; CI notarizes with the team API
    key from the `NOTARY_API_KEY*` secrets.
  - Release workflow: `.github/workflows/release.yml`, run by a `vX.Y.Z` tag on the current
    `main` commit, pushed or dispatched by hand on that tag. It is the only thing that
    publishes; the local `scripts/` rehearse and diagnose, and never publish a release.
  - Homebrew: the cask `martonpaulo/tap/windowhop` in the public `martonpaulo/homebrew-tap`
    repository (`brew install --cask martonpaulo/tap/windowhop`). `release.yml` bumps its
    version and sha256 when the optional `HOMEBREW_TAP_TOKEN` secret exists; otherwise bump
    them by hand after the release. The cask is `auto_updates`, so Sparkle updates an install
    from an older cask.
  - Update feed: Sparkle, from `https://windowhop.martonpaulo.com/appcast.xml`, which the deploy copies
    from the committed `appcast.xml`. `release.yml` writes that file only after the update ZIP is
    downloadable. WindowHop 2.6.0 and older read the same file on `raw.githubusercontent.com`, so it
    stays at the root of `main` for good ([#190](https://github.com/martonpaulo/windowhop/issues/190)). Each item's release notes are
    the site's `/release-notes/X.Y.Z/` page, rendered from `CHANGELOG.md` at deploy time
    (`docs/website.md`, [#128](https://github.com/martonpaulo/windowhop/issues/128)).
  - Publishing authority: the owner, by pushing the tag; only artifacts that passed
    verification in that run are published.
  - Secrets: `DEVELOPER_ID_CERT_P12`, `DEVELOPER_ID_CERT_PASSWORD`, `NOTARY_API_KEY`,
    `NOTARY_API_KEY_ID`, `NOTARY_API_ISSUER_ID`, and `SPARKLE_PRIVATE_KEY` in the GitHub
    secret store; the Sparkle EdDSA private key also lives in the login Keychain. No key
    material, certificate password, or signing log ever enters the repository.
- Skills baseline revision: `6a8b36b69955381df4c4c9a4a4caa91553106756`
- Skills baseline applied: `2026-12-17`
- Skills baseline divergence `documentation-standard` at `6a8b36b69955381df4c4c9a4a4caa91553106756`: not adopted; the rules stay in `docs/patterns.md` and the pages it names. The owner's choice (2026-12-17, [#207](https://github.com/martonpaulo/windowhop/issues/207)): keep the present pages until WindowHop 3.0.0 is out, then decide again

Treat these values as stable project decisions. Change an established identifier, license,
visibility, branch policy, versioning model, localization strategy, landing-page contract, or
release policy only through an explicit task that describes the migration and downstream
effects.
