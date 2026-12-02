# Reclaim website

The landing page and documentation, built with Next.js, Fumadocs, Tailwind and Motion, and exported as
static files. Pushing a change under `website/` to `main` builds the site and publishes it to GitHub Pages
(`.github/workflows/website.yml`).

```sh
npm install
npm run dev       # http://localhost:3000, no base path
npm run preview   # the static build in out/, served locally
```

- Docs pages are MDX in `content/docs/`; their order and sections are in `content/docs/meta.json`.
- The landing page is `app/(home)/page.tsx` with its sections in `components/home/`.
- The app name, repository, version and site URL live in `lib/shared.ts`. GitHub Pages serves the site at
  https://reclaim.mostofa.me (the custom domain is set in the repository's Pages settings); set `NEXT_PUBLIC_BASE_PATH` to host it under a
  folder instead.
- Screenshots are in `public/screenshots/` and must not show personal file paths. Icons and the social image come
  from `../brand/make_brand.py`.
