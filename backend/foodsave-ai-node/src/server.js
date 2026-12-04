import { createServer } from 'node:http';
import worker from './handler.js';

const PORT = Number(process.env.PORT || 8787);

const env = {
  FIREBASE_PROJECT_ID: process.env.FIREBASE_PROJECT_ID,
  GEMINI_API_KEY: process.env.GEMINI_API_KEY,
  GEMINI_MODEL:
    process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite',
};

if (!env.GEMINI_API_KEY || !env.FIREBASE_PROJECT_ID) {
  console.error('Missing required environment variables.');
  process.exit(1);
}

const server = createServer(async (req, res) => {
  try {
    const chunks = [];
    let size = 0;
    const maxBytes = 29_000_000;

    for await (const chunk of req) {
      size += chunk.length;

      if (size > maxBytes) {
        res.writeHead(413, {
          'Content-Type': 'application/json',
        });
        res.end(JSON.stringify({
          error: 'Request too large',
        }));
        return;
      }

      chunks.push(chunk);
    }

    const method = req.method || 'GET';
    const body = Buffer.concat(chunks);

    const request = new Request(
      `http://localhost:${PORT}${req.url}`,
      {
        method,
        headers: req.headers,
        ...(method !== 'GET' && method !== 'HEAD'
          ? { body }
          : {}),
      }
    );

    const response = await worker.fetch(request, env);

    res.writeHead(
      response.status,
      Object.fromEntries(response.headers.entries())
    );

    res.end(Buffer.from(await response.arrayBuffer()));

    console.log(
      `${method} ${req.url} -> ${response.status}`
    );
  } catch (error) {
    console.error('FoodSave backend error:', error.name);

    if (!res.headersSent) {
      res.writeHead(500, {
        'Content-Type': 'application/json',
      });
    }

    res.end(JSON.stringify({
      error: 'Internal server error',
    }));
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`FoodSave AI: http://127.0.0.1:${PORT}`);
  console.log(`Model: ${env.GEMINI_MODEL}`);
});
