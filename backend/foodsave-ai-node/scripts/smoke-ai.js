import { readFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { createWorker } from '../src/handler.js';

if (!process.env.GEMINI_API_KEY) {
  throw new Error('Missing GEMINI_API_KEY');
}

// Chi gia lap xac thuc trong script kiem thu.
// Khong thay doi xac thuc cua HTTP Server.
const worker = createWorker({
  verifyToken: async () => 'local-smoke-test',
});

const before = await readFile(
  `${homedir()}/Downloads/Kiwi_aka.jpg`
);

const after = await readFile(
  `${homedir()}/Downloads/kiwi_after.jpeg`
);

async function runTest(path, body) {
  console.log(`\n=== TEST ${path} ===`);

  const request = new Request(
    `http://localhost:8787${path}`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer smoke-test',
      },
      body: JSON.stringify(body),
    }
  );

  const response = await worker.fetch(
    request,
    process.env
  );

  console.log('HTTP:', response.status);
  console.log(
    JSON.stringify(await response.json(), null, 2)
  );

  if (response.status !== 200) {
    process.exitCode = 1;
  }
}

await runTest('/recognize', {
  imageBase64: before.toString('base64'),
  mimeType: 'image/jpeg',
});

await runTest('/compare', {
  beforeImageBase64: before.toString('base64'),
  beforeMimeType: 'image/jpeg',
  afterImageBase64: after.toString('base64'),
  afterMimeType: 'image/jpeg',
});
