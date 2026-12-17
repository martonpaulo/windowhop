# WindowHop security

Type: reference

WindowHop's answer to each item of the
[application-security standard](https://github.com/martonpaulo/workbench/blob/main/skills/bench-project-standards/references/security-standard.md),
checked on 2026-12-17 ([#143](https://github.com/martonpaulo/windowhop/issues/143)). The surfaces are the
native app and the static site. How to report a problem is in [SECURITY.md](../SECURITY.md).

| # | Item | Applies | Status | Evidence | Smallest fix |
| --- | --- | --- | --- | --- | --- |
| 1 | No hard-coded key | Yes: every repository | Met | The item 1 scan of every tracked file: two leads, both read and neither a key: Swift code in a test, and the password of the certificate copy that `release.yml` makes and deletes inside one run | None |
| 2 | No secret in Git history | Yes: every repository | Met | The item 2 scan of every commit, AltTab's included: four leads, all the two of item 1 | None |
| 3 | No privileged key in a client | Yes: a native app | Met | The app holds one public key, `SUPublicEDKey` | None |
| 4 | A public database key reaches only what row-level security allows | No: no database | Not applicable | No database | None |
| 5 | Row-level security on every table with personal data | No: no database | Not applicable | No database | None |
| 6 | No open policy in a multi-tenant project | No: no database | Not applicable | No database | None |
| 7 | Least privilege for every role and service | Yes: the app's permissions and the workflows | Met | The app has no entitlement. Accessibility is asked because switching needs it, Screen Recording only for Window Previews. Each workflow starts from `contents: read`, and a job adds only what it needs | None |
| 8 | No mass assignment | No: no API or database | Not applicable | No route | None |
| 9 | Parameterized queries | No: no database | Not applicable | No query | None |
| 10 | Validate every input from outside | Yes: window titles and the update feed | Met | A title is cleaned and shortened in `WindowHopKit` with tests. Sparkle checks the EdDSA signature of an archive before it opens it, and an archive with a changed signature was refused on 2026-12-17 ([#190](https://github.com/martonpaulo/windowhop/issues/190)). The app has no URL scheme | None |
| 11 | No sensitive screen without authentication | No: no account | Not applicable | Window titles are shown only to the person at the Mac | None |
| 12 | Validate the session on the server | No: no server | Not applicable | No session | None |
| 13 | `HttpOnly`, `Secure` and `SameSite` cookies | No: the site sets no cookie | Not applicable | No `Set-Cookie` in the site's answer | None |
| 14 | Hashed passwords and limited sign-in attempts | No: no sign-in | Not applicable | No password | None |
| 15 | HTTPS everywhere | Yes: the app and the site | Partial | `Info.plist` has no App Transport Security exception, and `validate.sh` requires the feed's HTTPS address. `http://` answers 301 to `https://`. GitHub Pages sends no HSTS header on a custom domain | None that a static page can make |
| 16 | Security headers | Yes: the site serves HTML | Partial | GitHub Pages lets a site set no header. The pages have no sign-in, no form and no cookie | None that a static page can make |
| 17 | Rate limits on AI routes and sensitive endpoints | No: no endpoint | Not applicable | No endpoint | None |
| 18 | Bot protection on public forms | No: no form | Not applicable | No form | None |
| 19 | Restricted uploads | No: no upload | Not applicable | No upload | None |
| 20 | Trimmed API responses | No: no API | Not applicable | No API | None |
| 21 | No leak in errors or logs | Yes: the app's log | Met | `WindowHopSupport/Log.swift` sets the rule: a title, an app name or a path is never public. Every `privacy: .public` value in `Sources/` is a count, a size, a process number, a state or an error code | None |
| 22 | Check a package before installing it | Yes: every repository | Met | One runtime package, Sparkle, pinned in `Package.resolved` with its checksum. Workflow actions are pinned by commit | None |
| 23 | Sensitive data encrypted at rest | No: no token and no private content | Not applicable | `UserDefaults` holds settings only; window pictures stay in memory ([storage.md](storage.md)) | None |
| 24 | Audit row-level security before delivery | No: no database | Not applicable | No database | None |
