import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { App } from '../../src/app/App.jsx';
import { AuthProvider } from '../../src/features/auth/AuthProvider.jsx';

describe('Phase 2 app shell', () => {
  it('renders the landing page route', () => {
    window.history.pushState({}, '', '/');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(
      screen.getByRole('heading', { name: /find campus print shops before you go/i }),
    ).toBeInTheDocument();
    expect(screen.getByRole('navigation', { name: 'Primary' })).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Browse sample shops' })).toHaveAttribute(
      'href',
      '/shops',
    );
  });
});
