import { test } from 'node:test';
import assert from 'node:assert/strict';
import { figureSentence, driveKey } from './figures.mjs';

const ids = { '05_ERD/erd-auth.drawio': 'ID_ERD_AUTH_0123456789', '05_ERD/physical-diagram.png': 'ID_PHYS_0123456789abc' };
const diagrams = 'D:/x/docs/Diagrams';

test('driveKey maps a diagram PNG to its draw.io source, a lone PNG to itself', () => {
  assert.equal(driveKey(`${diagrams}/05_ERD/erd-auth.png`, diagrams, ids), '05_ERD/erd-auth.drawio');
  assert.equal(driveKey(`${diagrams}/05_ERD/physical-diagram.png`, diagrams, ids), '05_ERD/physical-diagram.png');
  assert.equal(driveKey('D:/x/docs/Screenshots/sign-in.png', diagrams, ids), null);
});

test('a diagram figure links its draw.io file on Drive', () => {
  const s = figureSentence(10, 'Logical ERD of the auth tables', `${diagrams}/05_ERD/erd-auth.png`, { diagrams, ids });
  assert.equal(s, 'Figure 10 shows the logical ERD of the auth tables (<a href="https://drive.google.com/file/d/ID_ERD_AUTH_0123456789/view?usp=drive_link">erd-auth.drawio</a>).');
});

test('a screenshot gets the sentence without a link', () => {
  assert.equal(figureSentence(3, 'Sign-in page', 'D:/x/docs/Screenshots/sign-in.png', { diagrams, ids }), 'Figure 3 shows the sign-in page.');
});

test('a custom sentence replaces the caption after "shows"', () => {
  const s = figureSentence(1, 'ERD overview', `${diagrams}/05_ERD/erd-auth.png`, { diagrams, ids, custom: 'the ERD overview: the 27 main entities' });
  assert.match(s, /^Figure 1 shows the ERD overview: the 27 main entities \(<a href=/);
});

test('a diagram without a Drive ID fails the build', () => {
  assert.throws(() => figureSentence(1, 'X', `${diagrams}/07_Sequence/new.png`, { diagrams, ids }), /no Drive ID/);
});

test('md2html inserts pictures upright and counts figures across tables', async () => {
  const { execFileSync } = await import('node:child_process');
  const fs = await import('node:fs');
  const path = await import('node:path');
  const dir = path.join(import.meta.dirname, '../build/test-md2html');
  fs.mkdirSync(dir, { recursive: true });
  const md = path.join(dir, 'doc.md');
  const png = '../../../../docs/Diagrams/05_ERD/erd-app.png';
  fs.writeFileSync(md, `# A\n\n![Logical ERD: applications](${png})\n\nTable: Roles\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n![Second](${png} "the second diagram")\n`);
  execFileSync('node', [path.join(import.meta.dirname, 'md2html.mjs'), md, path.join(dir, 'doc.html')]);
  const html = fs.readFileSync(path.join(dir, 'doc.html'), 'utf8');
  assert.doesNotMatch(html, /-r\.png/);
  assert.match(html, /Figure 1 shows the logical ERD: applications \(<a href="https:\/\/drive\.google\.com\/file\/d\/[\w-]+\/view\?usp=drive_link">erd-app\.drawio<\/a>\)\./);
  assert.match(html, /Table 1 lists/);
  assert.match(html, /Figure 2 shows the second diagram \(<a /);
});
