import type { MetadataRoute } from 'next';
import { source } from '@/lib/source';
import { siteUrl } from '@/lib/shared';
import { docsFile, lastModified } from '@/lib/modified';

export const dynamic = 'force-static';

export default function sitemap(): MetadataRoute.Sitemap {
  return [
    { url: `${siteUrl}/`, lastModified: lastModified('app', 'components', 'lib'), changeFrequency: 'monthly', priority: 1 },
    ...source.getPages().map((page) => ({
      url: `${siteUrl}${page.url}/`,
      lastModified: lastModified(docsFile(page.path)),
      changeFrequency: 'monthly' as const,
      priority: page.slugs.length === 0 ? 0.8 : 0.7,
    })),
  ];
}
