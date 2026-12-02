import { execFileSync } from 'node:child_process';
import path from 'node:path';

/**
 * When a file in the website last changed, from git, so the sitemap and structured data give search engines real
 * dates rather than the build time. Undefined outside a git checkout or for a file not yet committed.
 */
export function lastModified(...files: string[]): Date | undefined {
  try {
    const out = execFileSync('git', ['log', '-1', '--format=%cI', '--', ...files], {
      cwd: process.cwd(),
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
    return out ? new Date(out) : undefined;
  } catch {
    return undefined;
  }
}

/** A docs page's source file, relative to the website folder. */
export const docsFile = (pagePath: string) => path.join('content/docs', pagePath);
