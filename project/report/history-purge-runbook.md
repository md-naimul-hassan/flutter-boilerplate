# Git History Purge Runbook — SEC-01, SEC-02, SEC-17

Prepared 2026-11-23. **Nothing in this runbook has been run against your repository or GitHub.** Every step that rewrites or force-pushes history is yours to run.

## What gets removed

| Secret | Location in history | How it is removed |
|---|---|---|
| Android upload keystore (SEC-01) | `.github/workflows/keystore_base64.txt` @ `5639900` | Path removed from all history |
| Stripe secret key (SEC-02) | `.env` (`92317ce`, `579d84a`), `lib/core/.env` (`d8bc6af`) | Paths removed from all history |
| Stripe secret key (SEC-02) | `lib/utils/payment_key.dart` (`0cbd98b`, removed `d8bc6af`) | Path removed from all history |
| Google service-account key (SEC-17) | `.github/workflows/play-store.md` @ `5639900` (blob `c854a1a42e8b9c87beb8857e20efe50e4facedf3`) | That one blob is stripped; later, clean versions of `play-store.md` are kept |

Not removed (checked, contain no secret values): `lib/core/secret_key/secret_key.dart` and `lib/config/secret_key/secret_key.dart` only read `dotenv.env['STRIPE…']` by variable name.

## Dry-run result (throwaway local mirror, 2026-11-23)

Run with `git filter-branch` using the same removal rules (git-filter-repo is not installed on this machine):

- Commits touching the four secret paths: **0**
- Keystore blob and blob `c854a1a…`: **gone**
- Commits containing `BEGIN … PRIVATE KEY`: **0** (was 2)
- Commits containing a Stripe `sk_`/`rk_` key pattern: **0** (was 4)
- Branch tips (`bloc`, `master`): **identical** to today except that the empty tracked `.github/workflows/keystore_base64.txt` is gone
- Commit count unchanged (130); `play-store.md` at `bloc` intact (60 lines, no key)

The local mirror had no `test` branch (it exists only on GitHub), so the real run below clones from GitHub to include all three branches.

---

## Step 0 — Revoke the credentials first (required)

Rewriting history does **not** make an exposed secret safe again. Clones, forks, CI caches and GitHub's cached commit views may already hold copies. Do these first, in any order:

1. **Stripe:** Dashboard → Developers → API keys → **Roll** the secret key (and any restricted keys). Review logs for use since 2024-07-16.
2. **Google Play upload key:** Play Console → Setup → App signing → **Request upload key reset**, then generate a new keystore. Update the `KEYSTORE_BASE64`, `STORE_PASSWORD`, `KEY_PASSWORD` and `KEY_ALIAS` GitHub secrets.
3. **Google service account:** Cloud Console → IAM → Service Accounts → the GitHub Actions account → Keys → **delete the old key**, create a new one, and update the `PLAY_STORE_JSON` GitHub secret. Review Play Console and Cloud audit logs since 2026-02-09.

## Step 1 — Get your uncommitted work onto GitHub first

Your working tree has uncommitted changes (the SEC-03/05/09/10/11/13/14 fixes and the report). The purge rewrites every commit hash, so commit and push them **before** purging so they are carried through:

```bash
cd /Users/development/flutter/project/flutter-boilerplate
```

```bash
git add -A && git commit -m "Security fixes: HTTPS, secure token storage, auth refresh, interceptor hardening"
```

```bash
git push origin bloc
```

Ask collaborators to push any open work too, and tell them not to push again until Step 8.

## Step 2 — Install git-filter-repo

```bash
brew install git-filter-repo
```

## Step 3 — Fresh mirror clone and offline backup

Work outside the project folder:

```bash
mkdir -p ~/purge-work && cd ~/purge-work && git clone --mirror https://github.com/md-naimul-hassan/flutter-boilerplate.git repo.git
```

Back up the original history so you can roll back. **This bundle still contains the secrets**: keep it offline and delete it in Step 9.

```bash
git -C ~/purge-work/repo.git bundle create ~/purge-work/BACKUP-contains-secrets.bundle --all
```

## Step 4 — Rewrite history

```bash
echo c854a1a42e8b9c87beb8857e20efe50e4facedf3 > ~/purge-work/strip-blobs.txt
```

```bash
cd ~/purge-work/repo.git && git filter-repo --invert-paths --path .env --path lib/core/.env --path lib/utils/payment_key.dart --path .github/workflows/keystore_base64.txt --strip-blobs-with-ids ~/purge-work/strip-blobs.txt
```

If filter-repo refuses because the clone "does not look fresh", re-run the same command with `--force` added (this clone is a fresh mirror, so that is safe here).

## Step 5 — Verify before pushing

Each of these must print `0`:

```bash
cd ~/purge-work/repo.git && git log --all --format=%h -- .env lib/core/.env lib/utils/payment_key.dart .github/workflows/keystore_base64.txt | wc -l
```

```bash
git log --all -G'BEGIN [A-Z ]*PRIVATE KEY' --format=%h | wc -l
```

```bash
git log --all -G'(sk|rk)_(live|test)_[0-9A-Za-z]{10,}' --format=%h | wc -l
```

```bash
git cat-file -e c854a1a42e8b9c87beb8857e20efe50e4facedf3 2>/dev/null; echo $?
```

(The last one must print `128` or another non-zero code, meaning the blob is gone.)

Check that all three branches are present:

```bash
git for-each-ref --format='%(refname:short)' refs/heads
```

## Step 6 — Allow the force-push

If `bloc`, `master` or `test` have branch protection or rulesets, temporarily allow force-pushes in GitHub → Settings → Branches / Rules. Turn them back on after Step 7.

## Step 7 — Force-push the rewritten branches and tags

filter-repo removes the `origin` remote as a safety measure, so add it back:

```bash
cd ~/purge-work/repo.git && git remote add origin https://github.com/md-naimul-hassan/flutter-boilerplate.git
```

```bash
git push --force origin 'refs/heads/*:refs/heads/*'
```

```bash
git push --force origin 'refs/tags/*:refs/tags/*'
```

Do not use `git push --mirror`: GitHub rejects updates to its read-only `refs/pull/*` refs.

Confirm GitHub now matches the rewritten branches:

```bash
git ls-remote --heads origin
```

## Step 8 — Clear what GitHub still holds

- **Cached commits and pull request refs:** old commits stay reachable by hash, and through `refs/pull/*` for any PRs, until GitHub support purges them. Open a request at support.github.com ("Remove sensitive data") and list the old commit hashes `0cbd98b`, `d8bc6af`, `92317ce`, `579d84a`, `5639900`, `bb61410`.
- **Forks:** a fork keeps the old history. List them:

```bash
gh api repos/md-naimul-hassan/flutter-boilerplate/forks --jq '.[].full_name'
```

- **Protection:** re-enable branch protection.
- **Secret scanning:** turn on secret scanning and push protection (Settings → Code security), or run:

```bash
gh api -X PATCH repos/md-naimul-hassan/flutter-boilerplate -f 'security_and_analysis[secret_scanning][status]=enabled' -f 'security_and_analysis[secret_scanning_push_protection][status]=enabled'
```

## Step 9 — Re-clone everywhere and clean up

Every existing clone still has the old history and must not push it back. On this machine:

```bash
mv /Users/development/flutter/project/flutter-boilerplate /Users/development/flutter/project/flutter-boilerplate-OLD
```

```bash
git clone https://github.com/md-naimul-hassan/flutter-boilerplate.git /Users/development/flutter/project/flutter-boilerplate
```

Copy back anything not tracked by git that you need (for example a local `.env` or `android/key.properties`), then delete the old folder and the backup:

```bash
rm -rf /Users/development/flutter/project/flutter-boilerplate-OLD ~/purge-work
```

Tell every collaborator to delete their clone and re-clone. Do **not** use `git pull` on an old clone: it would merge the old history back in.

## Step 10 — Stop it happening again

These are normal commits on the new clone:

1. Broaden the root `.gitignore`:

   ```gitignore
   .env
   .env.*
   **/.env
   *.jks
   *.keystore
   *.p12
   *.b64
   key.properties
   .github/workflows/keystore_base64.txt
   ```

2. Change `.github/workflows/play-store.md` line 46 so the keystore never lands in the repo:

   ```bash
   base64 -i android/app/upload-keystore.jks | pbcopy
   ```

3. Optionally add a pre-commit secret scanner (gitleaks).

## Rollback

If something goes wrong before Step 9, restore the original history from the bundle:

```bash
git clone --mirror ~/purge-work/BACKUP-contains-secrets.bundle ~/purge-work/restore.git
```

```bash
cd ~/purge-work/restore.git && git remote set-url origin https://github.com/md-naimul-hassan/flutter-boilerplate.git && git push --force origin 'refs/heads/*:refs/heads/*'
```

Rolling back puts the secrets back on GitHub, which is why Step 0 comes first.
