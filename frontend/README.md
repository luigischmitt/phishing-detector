# Phishing Detector site

Landing page for Phishing Detector, built with Next.js (App Router) and exported as a static site.

The design comes from the `Phishing Detector Landing` mockup. The page copy is in Brazilian Portuguese because that's who the site is for.

## Develop

```bash
cd frontend
npm install
npm run dev      # http://localhost:3000
```

## Build

```bash
npm run build    # static site in out/
```

`next.config.ts` sets `output: "export"`, so `out/` can be hosted on any static host (GitHub Pages, Netlify, and so on).

## Download

The "Baixar" buttons point to `public/PhishingDetector.dmg` (see `src/lib/download.ts`). To ship a new version, replace that file with the new DMG.

## Privacy

Fonts come through `next/font`, which downloads them at build time and serves them from the site. Visitors' browsers never call Google Fonts, and the site has no analytics or tracking.
