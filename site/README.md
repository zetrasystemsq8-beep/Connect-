# CONNECT website

A fast static site. No build step, no dependencies.

## Deploy on Vercel (about 2 minutes, from your phone browser)
1. vercel.com > Add New > Project > Import the GitHub repo `Connect-`.
2. **Root Directory: `site`** (tap Edit and choose the `site` folder).
3. Framework Preset: **Other**. Leave Build Command and Output Directory empty.
4. Deploy. You get a link like `connect-xxxx.vercel.app`. Add your own domain later in Settings > Domains.

Every push to the repo redeploys the site. App-only pushes do not need to touch `site`, and site-only pushes do not rebuild the APK.

## Edit things
- `config.js`: download links, repo, and the contact email (empty hides the Contact button).
- Download buttons use `releases/latest`, so they always point to the newest signed release. Nothing to change after a new release.
- The small line under the hero button (version, size, date) is read live from GitHub when the repo is public.
- Screenshots: replace the files in `assets/screens/` (same names) after a design update. Keep them about 480 px wide.
- Texts: `index.html`. Colours: top of `styles.css`.
- `privacy.html` and `terms.html` are drafts. Have a lawyer review them before launch.

## After you have a domain
Add `<link rel="canonical" href="https://yourdomain/">` and absolute `og:image` / `og:url` tags in `index.html` so links shared on WhatsApp and X show the preview image reliably.
