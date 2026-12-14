export function Alert({ variant = 'info', title, children }) {
  const role = variant === 'error' ? 'alert' : 'status';

  return (
    <div className={`alert alert-${variant}`} role={role}>
      {title ? <p className="alert-title">{title}</p> : null}
      {children ? <div className="alert-body">{children}</div> : null}
    </div>
  );
}
