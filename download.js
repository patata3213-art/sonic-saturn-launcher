const form = document.querySelector('#download-form');
form.addEventListener('submit', async event => {
  event.preventDefault();
  const button = form.querySelector('button');
  const password = form.querySelector('input');
  const status = form.querySelector('output');
  button.disabled = true;
  try {
    status.textContent = 'Scaricamento in corso…';
    const response = await fetch('sandbox-0.1.1.bin');
    if (!response.ok) throw new Error('Download interrotto. Riprova.');
    const bytes = new Uint8Array(await response.arrayBuffer());
    const material = await crypto.subtle.importKey('raw', new TextEncoder().encode(password.value.trim()), 'PBKDF2', false, ['deriveKey']);
    const key = await crypto.subtle.deriveKey({name:'PBKDF2', salt:bytes.slice(0,16), iterations:600000, hash:'SHA-256'}, material, {name:'AES-GCM', length:256}, false, ['decrypt']);
    const installer = await crypto.subtle.decrypt({name:'AES-GCM', iv:bytes.slice(16,28)}, key, bytes.subarray(28));
    const url = URL.createObjectURL(new Blob([installer], {type:'application/octet-stream'}));
    const link = document.createElement('a');
    link.href = url;
    link.download = 'Sonic-Saturn-Sandbox.msi';
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 60000);
    status.textContent = 'Apri Sonic-Saturn-Sandbox.msi dai download.';
    password.value = '';
  } catch (error) {
    status.textContent = error.name === 'OperationError' ? 'Verifica la password e riprova.' : 'Download interrotto. Riprova.';
  } finally { button.disabled = false; }
});
