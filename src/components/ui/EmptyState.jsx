export function EmptyState({ title = 'No results', message }) {
  return (
    <div className="state state-empty">
      <p className="state-title">{title}</p>
      {message ? <p className="muted">{message}</p> : null}
    </div>
  );
}
