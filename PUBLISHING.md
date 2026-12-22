# Publishing

- Repository: https://github.com/ahmadfaridabbas/CompleteType
- Website: https://ahmadfaridabbas.com/CompleteType/ (GitHub Pages, `main` branch, `/docs` folder)

## Release a new version

1. Raise both version numbers in `Packaging/Info.plist`.
2. Update the version in `docs/index.html` (visible text, `softwareVersion` and both download links) and in `README.md`.
3. Run `make test` and `make dmg`. This writes the disk image, the ZIP used by in-app updates, and `SHA256SUMS.txt` to `dist/`.
4. Commit and push. The website updates by itself.
5. Create the release:

   ```sh
   gh release create vX.Y dist/CompleteType-X.Y.dmg dist/CompleteType-X.Y.zip dist/SHA256SUMS.txt --title "CompleteType X.Y"
   ```

The website links to a file name that includes the version, so publish the release and the website change together.

## The release certificate

In-app updates are accepted only if they are signed with the "CompleteType Release" certificate. Create it once:

```sh
make signing-identity
```

This makes a self-signed certificate in your login keychain and writes the matching rule to `CTUpdateRequirement` in `Packaging/Info.plist`. `make dmg` then uses it by itself. The first time, macOS asks to let `codesign` use the key: choose **Always Allow**.

**Back it up** from Keychain Access (My Certificates, then Export) and keep the file and its password somewhere safe and private. If the key is lost, installed copies can no longer update themselves. If someone else gets it, they could sign updates that copies would accept.

To move to another certificate, such as a Developer ID, first publish a version signed with the old one whose `CTUpdateRequirement` describes the new one.

## Notarization

With a Developer ID certificate in the keychain, `make dmg` uses it by itself. Then:

```sh
xcrun notarytool store-credentials CompleteType   # once
make notarize
```

Notarizing changes the disk image, and `make notarize` rewrites the checksum. After this, remove the "not notarized" notes from the README, website and `Packaging/ReadMe.txt`.

## Artwork

`make site-art` redraws the website icons and social card from `Sources/CompleteType/Glyph.swift`.
