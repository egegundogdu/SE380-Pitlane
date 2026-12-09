// Runs only the HTTP authorization boundary. Dummy backend URL is never contacted.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const executable = process.env.DENO_EXECUTABLE ?? path.join(root, '.temp/deno/deno.exe');
const server = spawn(executable, [
  'run', '--allow-env', '--allow-net',
  '--config', path.join(root, 'functions/cleanup-worker/deno.json'),
  path.join(root, 'functions/cleanup-worker/index.ts'),
], {
  windowsHide: true,
  env: {
    ...process.env,
    DENO_DIR: process.env.DENO_DIR ?? path.join(root, '.temp/deno-cache'),
    GARAJ_CLEANUP_SECRET: 'local-test-secret-never-use-in-deployment-123456',
    SUPABASE_URL: 'http://127.0.0.1:1',
    SUPABASE_SERVICE_ROLE_KEY: 'dummy-local-test-key',
  },
  stdio: ['ignore', 'pipe', 'pipe'],
});

try {
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('Worker did not start in 15s')), 15000);
    const listen = (chunk) => {
      if (chunk.toString().includes('Listening on')) { clearTimeout(timeout); resolve(); }
    };
    server.stdout.on('data', listen);
    server.stderr.on('data', listen);
    server.on('error', reject);
    server.on('exit', (code) => { clearTimeout(timeout); reject(new Error(`Worker exited ${code}`)); });
  });
  assert.equal((await fetch('http://127.0.0.1:8000/')).status, 405);
  assert.equal((await fetch('http://127.0.0.1:8000/', { method: 'POST' })).status, 401);
  assert.equal((await fetch('http://127.0.0.1:8000/', {
    method: 'POST', headers: { 'x-cleanup-secret': 'wrong-secret', Authorization: 'Bearer dummy-user-jwt' },
  })).status, 401);
  console.log('PASS: worker rejects GET, absent secret, wrong secret and user JWT. No backend contacted.');
} finally {
  server.kill('SIGTERM');
}
