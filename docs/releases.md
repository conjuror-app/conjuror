# Publishing Conjuror

Publish releases in `conjuror-app/conjuror`. The `conjuror-app/releases`
repository retains historical downloads and feedback links for older apps.

## Set up notarization on a new Mac

Even if Xcode can sign and export the app, `make notarize` needs a separate
`conjuror-notary` Keychain profile. Check access without submitting a build.

```fish
xcrun notarytool history --keychain-profile "conjuror-notary"
```

Keep the Mac's screen unlocked while you run this command, `store-credentials`, or
`make notarize`, including over SSH or from a coding agent. While the screen is
locked, `notarytool` can't read the profile and may report that it doesn't exist.
Unlock the screen and check again before you recreate it.

If the command succeeds, the Mac is ready for notarization. If it reports
`No Keychain password item found for profile: conjuror-notary`, create the
profile once on this Mac.

1. Sign in to [account.apple.com](https://account.apple.com) with the Apple
   Account you use for Conjuror. Under **Sign-In and Security**, open
   **App-Specific Passwords** and generate a password.
2. Replace `you@example.com` with your Apple Account email and run the
   following command. Enter the app-specific password at the secure prompt.

   ```fish
   xcrun notarytool store-credentials "conjuror-notary" \
       --apple-id "you@example.com" \
       --team-id "Y54Z78V9M7"
   ```

3. Run the history command again to verify access. If `make notarize` failed
   because the profile was missing, rerun it using the existing archive.

## Publish a release

1. Update the app version, build number, and `CHANGELOG.md`. Run `make lint`
   and `make test`, then commit the release changes.
2. Create and push a source tag for that commit, such as `1.0.0-alpha.17`.
   Build from that tagged commit with a clean working copy.
3. Build and notarize using the configured Developer ID signing identity and
   the `conjuror-notary` keychain profile:

   ```fish
   make archive
   make notarize
   make zip
   ```

4. Put the release notes in a file outside the repository. Publish the app and
   matching symbols using the exact paths printed by `make zip`:

   ```fish
   ./scripts/publish-release.sh 1.0.0-alpha.17 /tmp/conjuror-release-notes.md builds/conjuror-1.0-alpha.17.zip builds/conjuror-1.0-alpha.17.dSYM.zip
   ```

   The script requires an existing remote tag, uploads both assets as a draft,
   then publishes it. Tags containing a hyphen are marked as prereleases.
   If uploading or publishing fails, inspect the draft before retrying. The
   script does not overwrite an existing release.

5. Download the published app ZIP and compare its SHA-256 with the local file.
   Check installation and launch on macOS. Update the website's download URL,
   release URL, and display name, and update the Homebrew cask's version, URL,
   and SHA-256.

Source tags and archive filenames are separate. Source tags use
`1.0.0-alpha.N`, while `make zip` creates `conjuror-1.0-alpha.N.zip` and
`conjuror-1.0-alpha.N.dSYM.zip` to match the Homebrew alpha cask's version.
Preserve historical filenames. Use explicit release URLs for alphas; GitHub's
`/releases/latest` shortcut excludes prereleases.
