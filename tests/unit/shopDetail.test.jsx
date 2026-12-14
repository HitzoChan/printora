import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { App } from '../../src/app/App.jsx';
import { AuthProvider } from '../../src/features/auth/AuthProvider.jsx';

describe('Shop detail page', () => {
  it('renders a sample shop and demo availability', () => {
    window.history.pushState({}, '', '/shops/demo-shop-01');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByRole('heading', { name: 'North Campus Print Corner' })).toBeInTheDocument();
    expect(screen.getByText(/not live information/i)).toBeInTheDocument();
    expect(screen.getByRole('table', { name: /sample availability slots/i })).toBeInTheDocument();
    expect(screen.getByText('Sample: limited slots')).toBeInTheDocument();
  });

  it('opens and closes the demo dialog with keyboard', () => {
    window.history.pushState({}, '', '/shops/demo-shop-01');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    fireEvent.click(screen.getByRole('button', { name: 'About this demo' }));
    expect(
      screen.getByRole('dialog', { name: 'Demo availability information' }),
    ).toBeInTheDocument();

    fireEvent.keyDown(document, { key: 'Escape' });
    expect(
      screen.queryByRole('dialog', { name: 'Demo availability information' }),
    ).not.toBeInTheDocument();
  });

  it('shows an empty state for unknown sample shop ids', () => {
    window.history.pushState({}, '', '/shops/unknown-shop');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByText('Sample shop not found')).toBeInTheDocument();
  });

  it('renders a safe not-found page for malformed encoded shop ids', () => {
    window.history.pushState({}, '', '/shops/%E0%A4%A');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByRole('heading', { name: 'Page not found' })).toBeInTheDocument();
    expect(screen.queryByText('Sample shop not found')).not.toBeInTheDocument();
  });
});
