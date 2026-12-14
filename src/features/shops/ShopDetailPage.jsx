import { useState } from 'react';
import { Alert } from '../../components/ui/Alert.jsx';
import { Button } from '../../components/ui/Button.jsx';
import { Dialog } from '../../components/ui/Dialog.jsx';
import { EmptyState } from '../../components/ui/EmptyState.jsx';
import { DEMO_DATA_NOTICE, getMockShopById } from './mockShops.js';

export function ShopDetailPage({ shopId }) {
  const [dialogOpen, setDialogOpen] = useState(false);
  const shop = getMockShopById(shopId);

  if (!shop) {
    return (
      <div className="page-stack">
        <p>
          <a href="/shops">Back to shop directory</a>
        </p>
        <EmptyState
          title="Sample shop not found"
          message="This demo listing does not exist. Choose a shop from the sample directory."
        />
      </div>
    );
  }

  return (
    <div className="page-stack">
      <p>
        <a href="/shops">Back to shop directory</a>
      </p>

      <section className="panel" aria-labelledby="shop-name">
        <p className="eyebrow">Sample shop listing (demo)</p>
        <h1 id="shop-name">{shop.name}</h1>
        <p className="muted">{shop.location}</p>
        <Alert variant="warning" title="Not live information">
          <p>{DEMO_DATA_NOTICE}</p>
        </Alert>
      </section>

      <section className="panel" aria-labelledby="shop-details-heading">
        <h2 id="shop-details-heading">Shop details</h2>
        <dl className="detail-grid">
          <div>
            <dt>Hours</dt>
            <dd>{shop.hours}</dd>
          </div>
          <div>
            <dt>Services</dt>
            <dd>{shop.services.join(', ')}</dd>
          </div>
          <div>
            <dt>Paper sizes</dt>
            <dd>{shop.paperSizes.join(', ')}</dd>
          </div>
          <div>
            <dt>Accepted files</dt>
            <dd>{shop.accepts}</dd>
          </div>
        </dl>
        <p className="muted">{shop.note}</p>
      </section>

      <section className="panel" aria-labelledby="availability-heading">
        <div className="section-header">
          <div>
            <h2 id="availability-heading">Sample availability</h2>
            <p className="muted">
              Demo labels only. No real-time capacity, reservations, or backend data are shown.
            </p>
          </div>
          <Button variant="secondary" onClick={() => setDialogOpen(true)}>
            About this demo
          </Button>
        </div>

        <div className="table-wrap">
          <table className="data-table">
            <caption className="visually-hidden">Sample availability slots for {shop.name}</caption>
            <thead>
              <tr>
                <th scope="col">Time slot</th>
                <th scope="col">Status (demo)</th>
              </tr>
            </thead>
            <tbody>
              {shop.availability.map((slot) => (
                <tr key={slot.slot}>
                  <th scope="row">{slot.slot}</th>
                  <td>{slot.status}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <Dialog
        open={dialogOpen}
        title="Demo availability information"
        onClose={() => setDialogOpen(false)}
      >
        <p>{DEMO_DATA_NOTICE}</p>
        <p className="muted">
          In later approved phases, availability and reservations will be handled by secure backend
          workflows. Phase 2 shows static sample content only.
        </p>
      </Dialog>
    </div>
  );
}
