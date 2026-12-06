// Lines of a Drive report that a rebuild would lose (plan Task 3).
//   node tools/docs/port-diff.mjs Report3   → compares build/drive-ref/<file> with the built docs/SEP490_Report/<file>
// Exit 1 when a Drive line is missing and not listed in src/port-exceptions.json ({ "<Name>": [{ line, why } | { lines, why }] }).
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const here = (...p) => path.join(import.meta.dirname, ...p);

const entities = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };
const decode = (s) => s.replace(/&(amp|lt|gt|quot|apos);/g, (_, e) => entities[e]).replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n));

export function paragraphs(docxPath) {
  const xml = execFileSync('unzip', ['-p', docxPath, 'word/document.xml'], { maxBuffer: 1 << 28 }).toString('utf8');
  return [...xml.matchAll(/<w:p[ >][\s\S]*?<\/w:p>/g)].map(([p]) =>
    decode([...p.matchAll(/<w:t(?:\s[^>]*)?>([^<]*)<\/w:t>|<w:tab\/>|<w:noBreakHyphen\/>/g)]
      .map((m) => m[1] ?? (m[0] === '<w:tab/>' ? '\t' : '-')).join('')));
}

export function normalize(line) {
  return line
    .replace(/[\u2011\u2010]/g, '-')
    .replace(/\u00a0/g, ' ')
    .replace(/\t\s*\d+\s*$/, '') // TOC and list-of-figures page number after the leader tab
    .replace(/\b(Figure|Table) \d+ *:/g, '$1 #:')
    .replace(/\b(Figure|Table) \d+/g, '$1 #')
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/([A-Za-z)])\d{1,3}$/, '$1') // TOC entries end in their page number, glued to the title
    .trim();
}

export const exceptionLines = (entries) => entries.flatMap((e) => e.lines ?? [e.line]);

export function driveOnly(drive, built, exceptions) {
  const have = new Set(built.map(normalize));
  const skip = new Set(exceptions.map(normalize));
  // A line without a word is a data cell (a count, a share): check-all.mjs checks those against facts.json.
  const worded = (l) => /\p{L}/u.test(l.replace(/\bshared\b/g, ''));
  return [...new Set(drive.map(normalize))].filter((l) => l && worded(l) && !have.has(l) && !skip.has(l));
}

if (process.argv[1] && path.resolve(process.argv[1]) === here('port-diff.mjs')) {
  const name = process.argv[2];
  const rel = JSON.parse(fs.readFileSync(here('outlines/templates.json'), 'utf8'))[name];
  if (!rel) { console.error(`unknown report ${name}`); process.exit(2); }
  const exc = exceptionLines(JSON.parse(fs.readFileSync(here('src/port-exceptions.json'), 'utf8'))[name] ?? []);
  const lost = driveOnly(paragraphs(here('build/drive-ref', path.basename(rel))), paragraphs(here('../..', rel)), exc);
  for (const l of lost) console.log(l);
  console.error(`${name}: ${lost.length} Drive line(s) missing from the build`);
  process.exit(lost.length ? 1 : 0);
}
