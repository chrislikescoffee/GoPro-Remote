// PROTOTYPE (THROWAWAY): Trivial one-command static server for the Hero5 Remote UI prototype.
// Run: node prototype/serve.mjs
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const htmlPath = path.join(__dirname, 'ui_prototype.html');
const PORT = 4173;

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
  fs.createReadStream(htmlPath).pipe(res);
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`Hero5 Remote UI Prototype running:`);
  console.log(`  Variant A (Pro Cinema Deck):          http://localhost:${PORT}/?variant=A`);
  console.log(`  Variant B (One-Handed Action Cockpit): http://localhost:${PORT}/?variant=B`);
  console.log(`  Variant C (Unified Workspace):         http://localhost:${PORT}/?variant=C`);
});
