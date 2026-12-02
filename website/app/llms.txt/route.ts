import { docsLlms } from '@/lib/source';
import { appName, docsContentRoute, downloadUrl, installCommand, repoUrl, siteUrl, tagline, version } from '@/lib/shared';

export const revalidate = false;

/** The llms.txt index (llmstxt.org): what Reclaim is, the facts people ask about, then every docs page as Markdown. */
export async function GET() {
  // The docs index in sidebar order, minus its own heading, linking each page's Markdown by its full URL.
  const docs = (await docsLlms.index())
    .replace(/^# .*\n+/, '')
    .replace(/\]\(\/docs(\/[^)]*)?\)/g, (_, slug = '') => `](${siteUrl}${docsContentRoute}${slug}/content.md)`)
    .replace(/\n{3,}/g, '\n\n')
    .trim();
  const text = `# ${appName}

> ${appName} is a ${tagline.charAt(0).toLowerCase() + tagline.slice(1)}. It scans the whole disk, finds build caches, node_modules and other dependencies, package-manager caches, Xcode DerivedData and Simulators, Docker leftovers, app caches and duplicate files, explains what is safe to delete, and frees the space in one click. It also uninstalls apps together with the files they leave in the Library.

- Price: free, MIT License. No account, analytics or paid tier.
- Requires: macOS 14 Sonoma or later, Apple silicon or Intel.
- Latest version: ${version}
- Install from Terminal: \`${installCommand}\`
- Install with Homebrew: \`brew trust kstmostofa/tap\` then \`brew install --cask kstmostofa/tap/reclaim-app\`
- Command-line tool: \`brew install kstmostofa/tap/reclaim\`
- Download: ${downloadUrl}
- Source code: ${repoUrl}
- Website: ${siteUrl}/

## Docs

${docs}

## Optional

- [All docs in one file](${siteUrl}/llms-full.txt): every docs page above, in full.
`;
  return new Response(text, { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
}
