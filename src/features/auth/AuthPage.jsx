import { useState } from 'react';
import { Alert } from '../../components/ui/Alert.jsx';
import { Button } from '../../components/ui/Button.jsx';
import { TextField } from '../../components/ui/TextField.jsx';
import { useAuth } from './useAuth.js';

function getHashParams() {
  const hash = window.location.hash.startsWith('#')
    ? window.location.hash.slice(1)
    : window.location.hash;
  return new URLSearchParams(hash);
}

function getUrlMode() {
  const hashParams = getHashParams();
  const searchParams = new URLSearchParams(window.location.search);
  return hashParams.get('type') || searchParams.get('type') || '';
}

function getInitialMessage() {
  const urlMode = getUrlMode();
  if (urlMode === 'recovery') {
    return {
      type: 'info',
      text: 'Recovery link detected. Waiting for a valid recovery session from Supabase before allowing password update.',
    };
  }
  if (
    urlMode === 'signup' ||
    urlMode === 'invite' ||
    urlMode === 'magiclink' ||
    urlMode === 'email_change'
  ) {
    return {
      type: 'info',
      text: 'Email link processed. If your account is provisioned and verified, you can sign in.',
    };
  }
  return null;
}

export function AuthPage() {
  const {
    supabase,
    user,
    loading,
    configError,
    isConfigured,
    passwordRecoveryReady,
    setPasswordRecoveryReady,
  } = useAuth();
  const [mode, setMode] = useState('sign_in');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [message, setMessage] = useState(getInitialMessage);
  const [busy, setBusy] = useState(false);
  const requestedRecovery = getUrlMode() === 'recovery';

  async function handleSignIn(event) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true);
    setMessage(null);
    const { error } = await supabase.auth.signInWithPassword({
      email: email.trim(),
      password,
    });
    setBusy(false);
    if (error) {
      // Generic-safe message from provider; do not expose secrets.
      setMessage({ type: 'error', text: error.message });
      return;
    }
    setPassword('');
    setMessage({ type: 'success', text: 'Signed in.' });
  }

  async function handleSignOut() {
    if (!supabase) return;
    setBusy(true);
    setMessage(null);
    const { error } = await supabase.auth.signOut();
    setBusy(false);
    if (error) {
      setMessage({ type: 'error', text: error.message });
      return;
    }
    setMessage({ type: 'success', text: 'Signed out.' });
  }

  async function handlePasswordResetRequest(event) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true);
    setMessage(null);
    const redirectTo = `${window.location.origin}/login`;
    const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), { redirectTo });
    setBusy(false);
    if (error) {
      setMessage({ type: 'error', text: error.message });
      return;
    }
    setMessage({
      type: 'success',
      text: 'If the account exists and reset is configured, a password reset email was requested. Check your inbox.',
    });
  }

  async function handlePasswordUpdate(event) {
    event.preventDefault();
    if (!supabase) return;
    if (!passwordRecoveryReady) {
      setMessage({
        type: 'error',
        text: 'Password update is blocked: no valid recovery session was detected. Use the reset link from your email again.',
      });
      return;
    }
    setBusy(true);
    setMessage(null);
    const { error } = await supabase.auth.updateUser({ password: newPassword });
    setBusy(false);
    if (error) {
      setMessage({ type: 'error', text: error.message });
      return;
    }
    setNewPassword('');
    setPasswordRecoveryReady(false);
    setMode('sign_in');
    setMessage({
      type: 'success',
      text: 'Password updated. You can continue with your active session or sign in again.',
    });
  }

  if (loading) {
    return (
      <section className="panel" aria-labelledby="auth-heading">
        <h1 id="auth-heading">Account</h1>
        <p className="muted">Loading session…</p>
      </section>
    );
  }

  return (
    <section className="panel" aria-labelledby="auth-heading">
      <p className="eyebrow">Phase 3 foundation</p>
      <h1 id="auth-heading">Account</h1>
      <p className="muted">
        Minimal authentication foundation. Public registration is disabled. Use a pre-provisioned
        synthetic test account.
      </p>

      {!isConfigured ? (
        <Alert type="warning" title="Supabase not configured">
          {configError || 'Missing Supabase public configuration.'} This local UI is safe to load,
          but auth actions require a confirmed development Supabase project and local environment
          variables.
        </Alert>
      ) : null}

      {message ? (
        <Alert type={message.type} title={message.type === 'error' ? 'Auth error' : 'Status'}>
          {message.text}
        </Alert>
      ) : null}

      {user ? (
        <div className="stack" aria-label="Signed-in session">
          <Alert type="success" title="Signed in">
            <p>
              <strong>Email:</strong> {user.email || 'Unknown'}
            </p>
            <p>
              <strong>User ID:</strong> <code>{user.id}</code>
            </p>
            <p>
              <strong>Email verified:</strong> {user.email_confirmed_at ? 'Yes' : 'No / pending'}
            </p>
          </Alert>
          <div className="actions">
            <Button onClick={handleSignOut} disabled={busy || !isConfigured}>
              Sign out
            </Button>
          </div>
        </div>
      ) : null}

      {!user && mode === 'sign_in' ? (
        <form className="stack" onSubmit={handleSignIn} aria-label="Sign in form">
          <TextField
            id="login-email"
            label="Email"
            type="email"
            name="email"
            autoComplete="email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
          />
          <TextField
            id="login-password"
            label="Password"
            type="password"
            name="password"
            autoComplete="current-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            required
          />
          <div className="actions">
            <Button type="submit" disabled={busy || !isConfigured}>
              {busy ? 'Signing in…' : 'Sign in'}
            </Button>
            <Button
              type="button"
              variant="secondary"
              onClick={() => setMode('reset_request')}
              disabled={busy}
            >
              Forgot password
            </Button>
          </div>
        </form>
      ) : null}

      {!user && mode === 'reset_request' ? (
        <form
          className="stack"
          onSubmit={handlePasswordResetRequest}
          aria-label="Password reset request form"
        >
          <TextField
            id="reset-email"
            label="Email"
            type="email"
            name="reset-email"
            autoComplete="email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
          />
          <div className="actions">
            <Button type="submit" disabled={busy || !isConfigured}>
              {busy ? 'Requesting…' : 'Send reset email'}
            </Button>
            <Button
              type="button"
              variant="secondary"
              onClick={() => setMode('sign_in')}
              disabled={busy}
            >
              Back to sign in
            </Button>
          </div>
        </form>
      ) : null}

      {passwordRecoveryReady ? (
        <form className="stack" onSubmit={handlePasswordUpdate} aria-label="Set new password form">
          <TextField
            id="new-password"
            label="New password"
            type="password"
            name="new-password"
            autoComplete="new-password"
            value={newPassword}
            onChange={(e) => setNewPassword(e.target.value)}
            required
            minLength={8}
          />
          <div className="actions">
            <Button type="submit" disabled={busy || !isConfigured}>
              {busy ? 'Updating…' : 'Update password'}
            </Button>
            <Button
              type="button"
              variant="secondary"
              onClick={() => setMode('sign_in')}
              disabled={busy}
            >
              Cancel
            </Button>
          </div>
        </form>
      ) : null}

      {requestedRecovery && !passwordRecoveryReady ? (
        <Alert type="warning" title="Recovery session required">
          A recovery link was detected, but password update remains locked until Supabase confirms a
          valid recovery session. If this link is expired or invalid, request a new reset email.
        </Alert>
      ) : null}

      <p className="muted small">
        Security note: privileged roles require MFA where supported. If MFA/assurance cannot be
        enforced by hosted project configuration, privileged operations must fail closed (no
        privileged workflows are enabled in this phase). Hosted Supabase Auth redirect URLs must be
        allowlisted to trusted development origins (for this flow: <code>/login</code> on the
        confirmed dev origin).
      </p>
    </section>
  );
}
