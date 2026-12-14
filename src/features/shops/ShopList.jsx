export function ShopList({ shops }) {
  return (
    <ul className="shop-grid" aria-label="Shop list">
      {shops.map((shop) => (
        <li key={shop.id} className="shop-card">
          <div className="shop-card-body">
            <p className="shop-card-eyebrow">Sample shop listing</p>
            <h2 className="shop-card-title">
              <a href={`/shops/${shop.id}`}>{shop.name}</a>
            </h2>
            <p className="muted">{shop.location}</p>
            <dl className="shop-meta">
              <div>
                <dt>Hours</dt>
                <dd>{shop.hours}</dd>
              </div>
              <div>
                <dt>Services</dt>
                <dd>{shop.services.join(', ')}</dd>
              </div>
            </dl>
          </div>
        </li>
      ))}
    </ul>
  );
}
