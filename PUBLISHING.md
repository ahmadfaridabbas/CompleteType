# Publishing

- Repository: https://github.com/ahmadfaridabbas/CompleteType
- Website: https://ahmadfaridabbas.com/CompleteType/ (GitHub Pages, `main` branch, `/docs` folder)

## Release a new version

1. Raise both version numbers in `Packaging/Info.plist`.
2. Update the version in `docs/index.html` (visible text, `softwareVersion` and both download links) and in `README.md`.
3. Run `make test` and `make dmg`. This writes the disk image and `SHA256SUMS.txt` to `dist/`.
4. Commit and push. The website updates by itself.
5. Create the release:

   ```sh
   gh release create vX.Y dist/CompleteType-X.Y.dmg dist/SHA256SUMS.txt --title "CompleteType X.Y"
   ```

The website links to a file name that includes the version, so publish the release and the website change together.

## Notarization

With a Developer ID certificate in the keychain, `make dmg` uses it by itself. Then:

```sh
xcrun notarytool store-credentials CompleteType   # once
make notarize
```

Notarizing changes the disk image, and `make notarize` rewrites the checksum. After this, remove the "not notarized" notes from the README, website and `Packaging/ReadMe.txt`.

## Artwork

`make site-art` redraws the website icons and social card from `Sources/CompleteType/Glyph.swift`.
