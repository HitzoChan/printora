export function ErrorState({ title = 'Something went wrong', message }) {
  return (
    <div className="state state-error" role="alert">
      <p className="state-title">{title}</p>
      {message ? <p className="muted">{message}</p> : null}
    </div>
  );
}
