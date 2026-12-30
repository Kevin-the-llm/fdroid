# Kevin F-Droid repo

An [F-Droid](https://f-droid.org/) repository with the Android apps of
[Kevin](https://github.com/kevin-the-llm): Kevin, Kevin Calendar,
Kevin Email, Kevin Maps, Kevin Tasks and Kevin Texts. F-Droid then installs and
updates them like any other app.

## Add it to F-Droid

In the F-Droid app, open Settings, then Repositories, tap +, and add:

```
https://kevin-the-llm.github.io/fdroid/repo
```

Each app is the same signed APK as on its repository's Releases page.

## How it is built

The Publish workflow runs right after each app release (the app's release
workflow starts it as the release bot, see below), every six hours, on every
push to `main`, and by hand. It:

1. downloads the APKs of the two newest releases of `kevin-app`, `kevin-calendar`,
   `kevin-email`, `kevin-maps`, `kevin-tasks` and `kevin-texts`, and checks each against its
   `.sha256` file and its SLSA build provenance (`scripts/fetch-apks.sh`). An APK
   passes only when its repo's release workflow built it on `main`, on a GitHub-hosted runner, and
   the shared `attest-files.yml` workflow in `kevin-the-llm/.github` signed it.
   All APKs must also be signed with the same key, because the Kevin apps share
   a login only with each other;
2. takes each version's section from the app's `CHANGELOG.md` as its "What's
   new" text (`scripts/write-changelogs.py`);
3. builds the repo index with fdroidserver and signs it with the repo key
   (`scripts/build-repo.sh`, settings in `config.yml`, app texts in
   `metadata/`);
4. replaces the `gh-pages` branch with the result (`scripts/push-pages.sh`).

The newest version of each app is offered. The one before it stays downloadable,
because a phone that has not refreshed yet still asks for it.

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
3. Make this repository and the app repositories public (the workflow
   reads their releases without a token of its own), run the Publish
   workflow once, then turn on
   GitHub Pages for the `gh-pages` branch.

Without the secrets, the workflow stops with a message that says so.

To publish right after each app release, the app repos need the release bot:
a GitHub App owned by the organization, with only the repository permission
Actions: read and write, installed on `fdroid` alone. Add its client ID and a
private key as the organization secrets `RELEASE_BOT_CLIENT_ID` and
`RELEASE_BOT_PRIVATE_KEY`, available to `kevin-app`,
`kevin-calendar`, `kevin-email`, `kevin-maps`, `kevin-tasks` and `kevin-texts`. Without it, a
release reaches F-Droid at the next six-hourly run.

## License

Apache-2.0.
