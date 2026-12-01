import type { NextConfig } from 'next'

const nextConfig: NextConfig = {
  output: 'standalone',
  // No next/image usage: turn off the /_next/image optimizer endpoint
  // (GHSA-2xp9-vwfh-vxw4 was an RCE in it; smaller attack surface going forward).
  images: { unoptimized: true },
}

export default nextConfig
