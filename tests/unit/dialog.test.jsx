import { fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { Dialog } from '../../src/components/ui/Dialog.jsx';

describe('Dialog accessibility', () => {
  it('wraps focus with Tab and Shift+Tab', () => {
    const onClose = vi.fn();
    render(
      <Dialog open={true} title="Test dialog" onClose={onClose}>
        <button type="button">Second action</button>
      </Dialog>,
    );

    const closeButton = screen.getByRole('button', { name: 'Close dialog' });
    const secondAction = screen.getByRole('button', { name: 'Second action' });
    const dialog = screen.getByRole('dialog', { name: 'Test dialog' });

    expect(dialog).toHaveFocus();

    // Shift+Tab from first focusable wraps to last.
    closeButton.focus();
    fireEvent.keyDown(document, { key: 'Tab', shiftKey: true });
    expect(secondAction).toHaveFocus();

    // Tab from last focusable wraps to first.
    fireEvent.keyDown(document, { key: 'Tab' });
    expect(closeButton).toHaveFocus();
  });

  it('closes on Escape and restores focus to the trigger', () => {
    const onClose = vi.fn();

    function Harness() {
      const [open, setOpen] = useState(false);
      return (
        <div>
          <button type="button" onClick={() => setOpen(true)}>
            Open dialog
          </button>
          <Dialog
            open={open}
            title="Test dialog"
            onClose={() => {
              onClose();
              setOpen(false);
            }}
          >
            <p>Dialog content</p>
          </Dialog>
        </div>
      );
    }

    render(<Harness />);
    const trigger = screen.getByRole('button', { name: 'Open dialog' });
    trigger.focus();
    fireEvent.click(trigger);

    expect(screen.getByRole('dialog', { name: 'Test dialog' })).toBeInTheDocument();
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(screen.queryByRole('dialog', { name: 'Test dialog' })).not.toBeInTheDocument();
    expect(trigger).toHaveFocus();
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
