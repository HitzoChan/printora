import { Alert } from '../../components/ui/Alert.jsx';
import { DEMO_DATA_NOTICE } from './mockShops.js';

export function LandingPage() {
  return (
    <div className="page-stack">
      <section className="panel hero" aria-labelledby="landing-heading">
        <p className="eyebrow">Printora prototype (Phase 2)</p>
        <h1 id="landing-heading">Find campus print shops before you go.</h1>
        <p className="muted hero-text">
          Printora is a student print reservation concept. This Phase 2 demo shows the public shop
          discovery interface using synthetic sample data only.
        </p>
        <p>
          <a className="button button-primary" href="/shops">
            Browse sample shops
          </a>
        </p>
      </section>

      <Alert variant="info" title="Demo notice">
        <p>{DEMO_DATA_NOTICE}</p>
      </Alert>

      <section className="panel" aria-labelledby="how-it-works-heading">
        <h2 id="how-it-works-heading">What this demo shows</h2>
        <ul className="check-list">
          <li>Public shop discovery pages with sample listings.</li>
          <li>Shop detail and sample availability labels (not live).</li>
          <li>Accessible, responsive UI components and states.</li>
        </ul>
        <p className="muted">
          Accounts, reservations, document uploads, and live availability are not implemented in
          Phase 2.
        </p>
      </section>
    </div>
  );
}
