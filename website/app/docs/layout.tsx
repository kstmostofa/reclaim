import { source } from '@/lib/source';
import { DocsLayout } from 'fumadocs-ui/layouts/docs';
import Link from 'next/link';
import { Coffee } from 'lucide-react';
import { baseOptions } from '@/lib/layout.shared';
import { coffeeUrl } from '@/lib/shared';

export default function Layout({ children }: LayoutProps<'/docs'>) {
  return (
    // The sidebar already lists every page, so the docs drop the header links the home page shows.
    <DocsLayout
      tree={source.getPageTree()}
      {...baseOptions()}
      links={[]}
      sidebar={{
        banner: coffeeUrl ? (
          <Link
            href="/#support"
            className="flex items-center gap-2 rounded-lg border border-fd-border px-3 py-2 text-sm text-fd-muted-foreground transition-colors hover:bg-fd-accent hover:text-fd-foreground"
          >
            <Coffee className="size-4" />
            Support Reclaim
          </Link>
        ) : undefined,
      }}
    >
      {children}
    </DocsLayout>
  );
}
