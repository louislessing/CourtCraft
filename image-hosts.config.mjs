/**
 * Image Hosts Configuration (add your image hosts here)
 *
 * NOTE: Kept as ESM (.mjs) so that next.config.mjs can `import { imageHosts }`
 * without falling back to CommonJS-default-export semantics, which previously
 * broke `next lint` with "Named export 'imageHosts' not found".
 */

export const imageHosts = [
    {
        protocol: 'https',
        hostname: 'images.unsplash.com',
    },
    {
        protocol: 'https',
        hostname: 'images.pexels.com',
    },
    {
        protocol: 'https',
        hostname: 'images.pixabay.com',
    },
    {
        protocol: 'https',
        hostname: 'img.rocket.new',
    },
];
