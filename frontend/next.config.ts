import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // Static export: the site is a single landing page plus the DMG,
  // so it can be hosted anywhere (GitHub Pages, any static host).
  output: "export",
  images: { unoptimized: true },
};

export default nextConfig;
