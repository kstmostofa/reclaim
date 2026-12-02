import { Hero } from '@/components/home/hero';
import { Story } from '@/components/home/story';
import { Cta, Faq, Features, Figures, Footer, Marquee, Support, Tour } from '@/components/home/sections';
import { faqs } from '@/lib/faqs';
import { appName, author, downloadUrl, gitConfig, releasesUrl, repoUrl, siteUrl, tagline, version } from '@/lib/shared';

const jsonLd = [
  {
    '@context': 'https://schema.org',
    '@type': 'SoftwareApplication',
    name: appName,
    description:
      'Reclaim scans your whole Mac, explains what is safe to delete — build caches, node_modules, app caches, Docker leftovers, duplicates — and removes what you tick in one click.',
    applicationCategory: 'UtilitiesApplication',
    operatingSystem: 'macOS 14 or later',
    processorRequirements: 'Apple silicon or Intel',
    softwareVersion: version,
    offers: { '@type': 'Offer', price: '0', priceCurrency: 'USD' },
    isAccessibleForFree: true,
    license: 'https://opensource.org/licenses/MIT',
    downloadUrl,
    installUrl: `${siteUrl}/docs/install/`,
    releaseNotes: releasesUrl,
    codeRepository: repoUrl,
    url: `${siteUrl}/`,
    image: `${siteUrl}/opengraph-image.png`,
    screenshot: `${siteUrl}/screenshots/overview.png`,
    featureList: [
      'Finds build caches, node_modules and other dependencies, and package-manager caches',
      'Xcode DerivedData, Simulator runtimes and Android tooling',
      'Docker, OrbStack and Colima clean-up with their own commands',
      'Three safety levels: Safe, Rebuild and Personal',
      'Disk Map, large files and byte-for-byte duplicate finder',
      'App uninstaller that removes leftover Library files',
      'Menu bar free-space monitor, schedules and low-space alerts',
      'reclaim command-line tool with JSON output',
    ],
    author: { '@type': 'Person', name: author, url: `https://github.com/${gitConfig.user}` },
    sameAs: [repoUrl],
  },
  { '@context': 'https://schema.org', '@type': 'WebSite', name: appName, url: `${siteUrl}/`, description: tagline, inLanguage: 'en' },
  {
    '@context': 'https://schema.org',
    '@type': 'FAQPage',
    mainEntity: faqs.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })),
  },
];

export default function HomePage() {
  return (
    <main className="grain">
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }} />
      <Hero />
      <Marquee />
      <Story />
      <Figures />
      <Features />
      <Tour />
      <Faq />
      <Support />
      <Cta />
      <Footer />
    </main>
  );
}
