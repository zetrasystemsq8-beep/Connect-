# Termux: install Batch 8 and push

The ZIP contains only new Batch 8 files, laid out from the repo root, so unzipping into your repo folder puts every
file in the right place. Nothing existing is overwritten.

Replace the two paths in the first block to match your phone, then run the blocks in order.

```bash
# 0. one-time: give Termux access to your phone storage, and make sure unzip/git exist
termux-setup-storage
pkg install -y unzip git

# 1. set your paths
ZIP=~/storage/downloads/connect_batch8.zip     # where you saved the ZIP
REPO=~/connect                                  # your CONNECT repo folder (the one with pubspec.yaml)

# 2. sanity checks
test -f "$ZIP" && echo "zip found" || echo "ZIP NOT FOUND"
test -f "$REPO/pubspec.yaml" && echo "repo found" || echo "REPO NOT FOUND"

# 3. see what is inside before touching anything
unzip -l "$ZIP"

# 4. unzip into the repo (new files only; -n = never overwrite an existing file)
cd "$REPO"
unzip -n "$ZIP"

# 5. review, commit and push
git status
git add lib/features/businesses lib/features/advertising supabase/functions/connect-biz-admin docs/batch8 INTEGRATION_BATCH8.md
git commit -m "Batch 8: Businesses directory, verification, featured, payments ledger, advertising"
git push
```

If `git push` asks you to set a branch or upstream, run the command it prints (for example
`git push -u origin main`).

After the push: do the manual shared-file edits in `INTEGRATION_BATCH8.md` (router, Explore tile, admin tile, Home banner),
then follow `docs/batch8/SETUP.md` and tick through `docs/batch8/TEST_CHECKLIST.md`.
