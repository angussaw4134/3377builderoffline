(() => {
  const panel = document.getElementById('highzone-menu');
  const canvas = panel.querySelector('canvas');
  const output = panel.querySelector('output');

  function generate() {
    const bytes = crypto.getRandomValues(new Uint8Array(8));
    const payload = 'DEMO:' + Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('').toUpperCase();
    const { modules } = DemoQREncoder.create(payload, { errorCorrectionLevel: 'M' });
    const margin = 4;
    const scale = 8;
    canvas.width = canvas.height = (modules.size + margin * 2) * scale;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = 'white';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.fillStyle = 'black';
    for (let y = 0; y < modules.size; y++) {
      for (let x = 0; x < modules.size; x++) {
        if (modules.get(y, x)) ctx.fillRect((x + margin) * scale, (y + margin) * scale, scale, scale);
      }
    }
    output.textContent = payload;
  }

  document.getElementById('open-demo-qr').addEventListener('click', () => {
    generate();
    panel.showModal();
  });
  document.getElementById('new-demo-qr').addEventListener('click', generate);
  document.getElementById('close-demo-qr').addEventListener('click', () => panel.close());
})();
