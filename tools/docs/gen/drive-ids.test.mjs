// Every diagram source has its Drive file ID, so the reports can link to it (plan Task 2).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const root = join(import.meta.dirname, '..', '..', '..', 'docs', 'Diagrams');
const idsFile = join(import.meta.dirname, '..', 'data', 'drive-ids.json');

const drawios = () => readdirSync(root, { withFileTypes: true })
  .filter(d => d.isDirectory())
  .flatMap(d => readdirSync(join(root, d.name)).filter(f => f.endsWith('.drawio')).map(f => `${d.name}/${f}`));

test('everyDiagramHasAnId', () => {
  assert.ok(existsSync(idsFile), 'data/drive-ids.json is missing');
  const ids = JSON.parse(readFileSync(idsFile, 'utf8'));
  const files = drawios();
  assert.deepEqual(files.filter(f => !ids[f]), [], 'diagrams without an ID');
  assert.deepEqual(Object.keys(ids).filter(k => !existsSync(join(root, k))), [], 'IDs without a file');
  for (const [k, v] of Object.entries(ids)) assert.match(v, /^[A-Za-z0-9_-]{20,}$/, k);
});
