import { Layout } from '../components/Layout.jsx';
import { AuthPage } from '../features/auth/AuthPage.jsx';
import { LandingPage } from '../features/shops/LandingPage.jsx';
import { ShopDetailPage } from '../features/shops/ShopDetailPage.jsx';
import { ShopDiscoveryPage } from '../features/shops/ShopDiscoveryPage.jsx';

function NotFoundPage() {
  return (
    <section className="panel" aria-labelledby="not-found-heading">
      <h1 id="not-found-heading">Page not found</h1>
      <p className="muted">The requested page does not exist.</p>
      <p>
        <a href="/">Go to the home page</a>
      </p>
    </section>
  );
}

function normalizePathname(pathname) {
  if (!pathname) return '/';
  if (pathname.length > 1 && pathname.endsWith('/')) return pathname.slice(0, -1);
  return pathname;
}

function decodeShopId(encodedId) {
  try {
    return decodeURIComponent(encodedId);
  } catch {
    return null;
  }
}

function getPage(pathname) {
  if (pathname === '/') return <LandingPage />;
  if (pathname === '/shops') return <ShopDiscoveryPage />;
  if (pathname === '/login') return <AuthPage />;

  const shopMatch = pathname.match(/^\/shops\/([^/]+)$/);
  if (shopMatch) {
    const shopId = decodeShopId(shopMatch[1]);
    if (shopId === null) return <NotFoundPage />;
    return <ShopDetailPage shopId={shopId} />;
  }

  return <NotFoundPage />;
}

export function App() {
  const pathname = normalizePathname(window.location.pathname);

  return <Layout currentPath={pathname}>{getPage(pathname)}</Layout>;
}
