# Kevin F-Droid repo

An [F-Droid](https://f-droid.org/) repository with the Android apps of
[Kevin](https://github.com/kevin-the-llm): Kevin, Kevin Email and Kevin Texts.
F-Droid then installs and updates them like any other app.

## Add it to F-Droid

In the F-Droid app, open Settings, then Repositories, tap +, and add:

```
https://kevin-the-llm.github.io/fdroid/repo
```

Each app is the same signed APK as on its repository's Releases page.

## How it is built

Each app's version here is pinned in its `metadata/<package>.yml`, in
`CurrentVersion` and `CurrentVersionCode`. After an app release, the app's
release workflow (through the shared `update-fdroid.yml`) opens a PR here, as
the release bot, that moves the pin. That PR changes only those two lines, so
the Claude reviews skip it and the merge bot merges it.

The Publish workflow runs on every push to `main` (so right after a pin PR
merges), every six hours, and by hand. It:

1. downloads the APK of the pinned release of each app in `metadata/` (the
   repo is its `SourceCode`, the tag is `v<CurrentVersion>`), and checks it
   against its `.sha256` file, its SLSA build provenance and the pin
   (`scripts/fetch-apks.sh`). An APK passes only when its repo's release
   workflow built it on `main`, on a GitHub-hosted runner, the shared
   `attest-files.yml` workflow in `kevin-the-llm/.github` signed it, and its
   package and versionCode are the pinned ones;
2. builds the repo index with fdroidserver and signs it with the repo key
   (`scripts/build-repo.sh`, settings in `config.yml`, app texts in
   `metadata/`);
3. replaces the `gh-pages` branch with the result (`scripts/push-pages.sh`).

Only the pinned version of each app is offered. To roll an app back, open a
PR that sets its pin to an older release.

## Setup (once, by an owner of the organization)

1. Make a repo signing key, and keep an offline copy of it. F-Droid trusts
   the repo by this key's fingerprint, so a new key means everyone adds the
   repo again.

   ```sh
   keytool -genkeypair -keystore fdroid-repo.jks -alias kevin-fdroid \
     -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Kevin F-Droid repo"
   ```

2. Add four repository secrets: `FDROID_KEYSTORE_BASE64` (the output of
   `base64 -w0 fdroid-repo.jks`), `FDROID_KEYSTORE_PASSWORD`,
   `FDROID_KEY_ALIAS` (`kevin-fdroid`) and `FDROID_KEY_PASSWORD`.
3. Make this repository and the three app repositories public (the workflow
   reads their releases without a token of its own), run the Publish
   workflow once, then turn on
   GitHub Pages for the `gh-pages` branch.

Without the secrets, the workflow stops with a message that says so.

To pin each app release here, the app repos need the release bot: a GitHub
App owned by the organization, with the repository permissions Contents and
Pull requests: read and write, installed on `fdroid` and the app repos. Add
its client ID and a private key as the organization secrets
`RELEASE_BOT_CLIENT_ID` and `RELEASE_BOT_PRIVATE_KEY`, available to
`kevin-app`, `kevin-email` and `kevin-texts`. Without it, a release reaches
F-Droid only when someone opens the pin PR by hand.

## License

Apache-2.0.
