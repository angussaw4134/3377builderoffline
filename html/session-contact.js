(() => {
  const id = '05a8f243f9dce0f6f0046a6595e7e3a8a5aa0081758baa26c4fe6f5e99e72c5b57';
  document.querySelector('.session-id').textContent = id;
  document.querySelectorAll('.copy-session').forEach(button => {
    button.addEventListener('click', async () => {
      const output = button.closest('section, dialog').querySelector('.copy-result');
      try {
        await navigator.clipboard.writeText(id);
        output.textContent = 'Session ID copied.';
      } catch {
        const value = button.closest('section, dialog').querySelector('.session-id, #welcome-message');
        const range = document.createRange();
        range.selectNodeContents(value);
        const selection = window.getSelection();
        selection.removeAllRanges();
        selection.addRange(range);
        output.textContent = 'Session ID selected. Tap Copy.';
      }
    });
  });
})();
