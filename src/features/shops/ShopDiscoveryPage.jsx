import { useState } from 'react';
import { Alert } from '../../components/ui/Alert.jsx';
import { Button } from '../../components/ui/Button.jsx';
import { EmptyState } from '../../components/ui/EmptyState.jsx';
import { ErrorState } from '../../components/ui/ErrorState.jsx';
import { LoadingState } from '../../components/ui/LoadingState.jsx';
import { TextField } from '../../components/ui/TextField.jsx';
import { DEMO_DATA_NOTICE, mockShops } from './mockShops.js';
import { ShopList } from './ShopList.jsx';

export function ShopDiscoveryPage() {
  const [query, setQuery] = useState('');
  const [viewState, setViewState] = useState('ready');

  const normalizedQuery = query.trim().toLowerCase();
  const filteredShops = mockShops.filter((shop) => {
    if (!normalizedQuery) return true;
    const haystack = [shop.name, shop.location, ...shop.services, ...shop.paperSizes]
      .join(' ')
      .toLowerCase();
    return haystack.includes(normalizedQuery);
  });

  return (
    <div className="page-stack">
      <section className="panel" aria-labelledby="shops-heading">
        <p className="eyebrow">Public shop discovery (demo)</p>
        <h1 id="shops-heading">Find a print shop</h1>
        <p className="muted">
          Browse sample print shop listings for the Printora Phase 2 UI. This page uses local demo
          data only and does not connect to a backend.
        </p>
        <Alert variant="info" title="Demo notice">
          <p>{DEMO_DATA_NOTICE}</p>
        </Alert>
      </section>

      <section className="panel" aria-labelledby="shop-search-heading">
        <h2 id="shop-search-heading">Search sample shops</h2>
        <form className="search-row" onSubmit={(event) => event.preventDefault()}>
          <TextField
            id="shop-search"
            label="Search by name, location, or service"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder="e.g. A4 or color printing"
            helpText="Filter runs locally in your browser. No search request is sent."
          />
        </form>
        <div className="demo-state-controls" aria-label="Demo state controls">
          <p className="muted" id="demo-state-label">
            Preview UI states (demo only):
          </p>
          <div className="button-row" aria-labelledby="demo-state-label">
            <Button
              variant={viewState === 'ready' ? 'primary' : 'secondary'}
              onClick={() => setViewState('ready')}
              aria-pressed={viewState === 'ready'}
            >
              Ready
            </Button>
            <Button
              variant={viewState === 'loading' ? 'primary' : 'secondary'}
              onClick={() => setViewState('loading')}
              aria-pressed={viewState === 'loading'}
            >
              Loading
            </Button>
            <Button
              variant={viewState === 'error' ? 'primary' : 'secondary'}
              onClick={() => setViewState('error')}
              aria-pressed={viewState === 'error'}
            >
              Error
            </Button>
          </div>
        </div>
      </section>

      <section aria-labelledby="results-heading" className="page-stack">
        <div className="section-header">
          <h2 id="results-heading">Sample shop results</h2>
          <p className="muted" aria-live="polite">
            {filteredShops.length} shop{filteredShops.length === 1 ? '' : 's'} shown
          </p>
        </div>

        {viewState === 'loading' ? <LoadingState label="Loading sample shopsâ€¦" /> : null}
        {viewState === 'error' ? (
          <ErrorState message="This is a demo error state. No real data request was made." />
        ) : null}
        {viewState === 'ready' && filteredShops.length === 0 ? (
          <EmptyState
            title="No matching sample shops"
            message="Try a different search term. This list is local demo data."
          />
        ) : null}
        {viewState === 'ready' && filteredShops.length > 0 ? (
          <ShopList shops={filteredShops} />
        ) : null}
      </section>
    </div>
  );
}
