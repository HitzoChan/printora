import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { App } from '../../src/app/App.jsx';
import { AuthProvider } from '../../src/features/auth/AuthProvider.jsx';

describe('Auth page (Phase 3 foundation)', () => {
  it('renders login page with configuration warning when Supabase env is missing', () => {
    window.history.pushState({}, '', '/login');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByRole('heading', { name: 'Account' })).toBeInTheDocument();
    expect(screen.getByText(/Supabase not configured/i)).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Sign in' })).toBeDisabled();
    expect(screen.getByLabelText('Email')).toBeInTheDocument();
  });

  it('does not show password update form from recovery URL alone without a recovery session', () => {
    window.history.pushState({}, '', '/login#type=recovery&access_token=fake');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByText(/Recovery session required/i)).toBeInTheDocument();
    expect(screen.queryByLabelText('New password')).not.toBeInTheDocument();
  });
});
