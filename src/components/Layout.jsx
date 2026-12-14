import { useAuth } from '../features/auth/useAuth.js';

const links = [
  { href: '/', label: 'Home' },
  { href: '/shops', label: 'Shops' },
  { href: '/login', label: 'Account' },
];

export function Layout({ currentPath, children }) {
  const { user, isConfigured } = useAuth();
  const authLabel = !isConfigured ? 'Auth not configured' : user ? 'Signed in' : 'Signed out';

  return (
    <div className="app">
      <a className="skip-link" href="#main-content">
        Skip to content
      </a>

      <header className="site-header">
        <div className="container header-inner">
          <a className="brand" href="/" aria-label="Printora home">
            <span className="brand-mark" aria-hidden="true">
              P
            </span>
            <span className="brand-name">Printora</span>
          </a>

          <div className="header-right">
            <nav aria-label="Primary">
              <ul className="nav-list">
                {links.map((link) => {
                  const isCurrent = currentPath === link.href;
                  return (
                    <li key={link.href}>
                      <a
                        className="nav-link"
                        href={link.href}
                        aria-current={isCurrent ? 'page' : undefined}
                      >
                        {link.label}
                      </a>
                    </li>
                  );
                })}
              </ul>
            </nav>
            <p className="auth-status" aria-label="Authentication status">
              {authLabel}
            </p>
          </div>
        </div>
      </header>

      <main id="main-content" className="container main-content" tabIndex={-1}>
        {children}
      </main>

      <footer className="site-footer">
        <div className="container footer-inner">
          <p>
            <strong>Printora</strong> — student print reservation prototype.
          </p>
          <p className="muted">
            Phase 3 foundation: auth/database scaffolding (no hosted project connected by this UI).
          </p>
        </div>
      </footer>
    </div>
  );
}
