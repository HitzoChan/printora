export function LoadingState({ label = 'Loading…' }) {
  return (
    <div className="state state-loading" role="status" aria-live="polite">
      <p>{label}</p>
    </div>
  );
}
