# Release guide

ScreenVault uses semantic versions. `1.0.0` is the first complete personal
product release.

## Before tagging

1. Update the version in `package.json`, `apps/web/package.json`,
   `packages/contracts/package.json`, `apps/helper/pyproject.toml` and
   `apps/helper/src/screenvault_helper/__init__.py`.
2. Add the release notes to `CHANGELOG.md`.
3. Run the checks:

   ```bash
   npm run lint:web
   npm run typecheck
   npm run build:web
   cd apps/helper && python -m pytest
   ```

4. Build a clean zip locally if wanted:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\package-release.ps1
   ```

   or `./scripts/package-release.sh`. The zip excludes dependencies, virtual
   environments, build output, secrets and downloaded media.

## Tag and publish

```bash
git add -A
git commit -m "release: ScreenVault v1.0.0"
git push
git tag v1.0.0
git push origin v1.0.0
```

Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds the
clean zip and attaches it to a GitHub Release. The repository stays private,
so only signed-in authorised users can download it.

## Updating an installed copy

Download the new release zip, unzip it over the old folder (or pull with Git),
then run the installer once more. Pairing, settings, history and downloads are
stored outside the project folder and are kept.
