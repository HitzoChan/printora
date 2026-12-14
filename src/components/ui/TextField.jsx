export function TextField({
  id,
  label,
  type = 'text',
  value,
  onChange,
  helpText,
  placeholder,
  ...props
}) {
  const helpId = helpText ? `${id}-help` : undefined;

  return (
    <div className="field">
      <label className="field-label" htmlFor={id}>
        {label}
      </label>
      <input
        id={id}
        className="field-input"
        type={type}
        value={value}
        onChange={onChange}
        placeholder={placeholder}
        aria-describedby={helpId}
        {...props}
      />
      {helpText ? (
        <p className="field-help" id={helpId}>
          {helpText}
        </p>
      ) : null}
    </div>
  );
}
