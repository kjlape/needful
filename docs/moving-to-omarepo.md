# Moving Needful onto omarepo

Needful publishes today from `../needful/bin/release-*`: the pacman repository
is on the GitHub release marked Latest, the Flatpak repository and the appcast
are on gh-pages, and the dmgs are on GitHub releases. Existing installs read
from those places, so the move is in three steps, and nobody has to reinstall.

Needful publishes to the `omarepo` deployment (`../pkgs.rails.quest`, served at
https://pkgs.lape.dev). `.omarepo.conf` (from `omarepo init`) holds Needful's
settings. Commit it, and it must be at the tag being published.

## 1. Reuse Needful's GPG key

The deployment's `GPG_KEY` (in `../pkgs.rails.quest/deployment.conf`) is already
the same fingerprint as `NEEDFUL_GPG_KEY`. Machines that already
trust it don't trust anything new, and Flatpak can follow a redirect without
importing another key.

## 2. Publish the next release to both places

Bump Needful as usual, then make one release that goes out the old way and
the new way:

1. In `../needful/bin/build-macos`, point the feed at the bucket:
   `SUFeedURL` = `https://pkgs.lape.dev/macos/needful/appcast.xml`. Copies that
   update to this build follow the new feed from then on.
2. Build as today. `bin/release-arch` leaves the package in
   `build/release-assets/v<version>/`, `bin/flatpak` writes `build/needful.flatpak`
   (run it on the tagged commit), and `bin/build-macos` makes the dmg.
3. Publish those files, on the Linux box:

   ```sh
   omarepo publish build/release-assets/v<version>/lape-needful-*.pkg.tar.zst build/needful.flatpak --push
   ```

   and on the Mac, with the notarized dmg:
   `omarepo publish <path>/Needful-<version>.dmg --push`.
4. For machines still on the old channels until step 3 below, also publish the old
   way (`bin/release-arch --publish`, `bin/release-macos --publish`). Old copies on
   the Mac then get the build that points to the new feed.

## 3. Point the old channels at the new ones

- **Flatpak** follows a redirect by itself. In Needful's gh-pages checkout
  (`build/pages`), run:

  ```sh
  flatpak build-update-repo --redirect-url=https://pkgs.lape.dev/flatpak/repo/ \
      --gpg-sign="$NEEDFUL_GPG_KEY" build/pages/flatpak/repo
  ```

  and push gh-pages. On their next `flatpak update`, installs move their
  `needful` remote to the bucket.
- **pacman** has no redirect. Machines replace the `[needful]` section in
  `/etc/pacman.conf` with the `[omarepo]` one from https://pkgs.lape.dev/. With
  the same key, there's nothing else to do. Until every machine has
  switched, keep running `bin/release-arch --publish`, or say so once in the release
  notes.
- **macOS** needs nothing more after step 2.

After that, Needful's `bin/release-*` scripts and gh-pages can go. A release is
then: build, and `omarepo publish <files> --push`. The build steps to keep:

- **Arch**: what `bin/release-arch` does up to `extra-x86_64-build`: export the tag with
  `git archive`, fill in `_tarball` and `_sha256`, and build in the chroot. The package
  can go unsigned, because omarepo signs it.
- **Flatpak**: `bin/flatpak`, with the metainfo release entry from `bin/release-flatpak`.
- **macOS**: `bin/build-macos` with a Developer ID identity, then notarize and staple.
  Notarization needs the hardened runtime, which the script leaves off today because
  library validation refuses frameworks signed without a team. A Developer ID
  gives everything a team, so that reason goes away.
