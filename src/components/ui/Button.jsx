export function Button({ type = 'button', variant = 'secondary', className = '', ref, ...props }) {
  const classes = ['button', `button-${variant}`, className].filter(Boolean).join(' ');

  return <button ref={ref} type={type} className={classes} {...props} />;
}
