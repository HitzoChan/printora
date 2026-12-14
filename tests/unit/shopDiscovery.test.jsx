import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { App } from '../../src/app/App.jsx';
import { AuthProvider } from '../../src/features/auth/AuthProvider.jsx';

describe('Shop discovery page', () => {
  it('renders sample shops and filters locally', () => {
    window.history.pushState({}, '', '/shops');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    expect(screen.getByRole('heading', { name: 'Find a print shop' })).toBeInTheDocument();
    expect(screen.getByText(/sample information and are not live/i)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'North Campus Print Corner' })).toBeInTheDocument();

    fireEvent.change(screen.getByLabelText(/search by name, location, or service/i), {
      target: { value: 'no-match-value' },
    });

    expect(screen.getByText('No matching sample shops')).toBeInTheDocument();
  });

  it('shows demo loading and error states', () => {
    window.history.pushState({}, '', '/shops');
    render(
      <AuthProvider>
        <App />
      </AuthProvider>,
    );

    fireEvent.click(screen.getByRole('button', { name: 'Loading' }));
    expect(screen.getByText(/Loading sample shops/)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'Error' }));
    expect(screen.getByText(/demo error state/i)).toBeInTheDocument();
  });
});
