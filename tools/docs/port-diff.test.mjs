import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalize, driveOnly } from './port-diff.mjs';

test('normalize drops TOC page numbers', () => {
  assert.equal(normalize('I. Record of Changes13'), 'I. Record of Changes');
  assert.equal(normalize('1.1 Project Information	5'), '1.1 Project Information');
  assert.equal(normalize('Room 101'), 'Room 101');
});
test('normalize ignores figure and table numbers', () => {
  assert.equal(normalize('Figure 38 shows the x (a.drawio).'), 'Figure # shows the x (a.drawio).');
  assert.equal(normalize('Table 7: Roles'), 'Table #: Roles');
  assert.equal(normalize('Table 7 : Roles'), 'Table #: Roles');
});
test('normalize folds non-breaking hyphens and spaces', () => {
  assert.equal(normalize('UC‑07'), 'UC-07');
  assert.equal(normalize('  a    b '), 'a b');
});
test('driveOnly lists lines missing from the build', () => {
  assert.deepEqual(driveOnly(['a', 'b'], ['a'], []), ['b']);
  assert.deepEqual(driveOnly(['a', 'b'], ['a'], ['b']), []);
  assert.deepEqual(driveOnly(['', 'a'], [], []), ['a']);
});
test('driveOnly skips lines without words: data cells checked by check-all', () => {
  assert.deepEqual(driveOnly(['87,048', '58 %', '352 (+1 shared)', 'Zalo'], [], []), ['Zalo']);
});
test('exceptionLines reads single lines and groups', async () => {
  const { exceptionLines } = await import('./port-diff.mjs');
  assert.deepEqual(exceptionLines([{ line: 'a', why: 'x' }, { lines: ['b', 'c'], why: 'y' }]), ['a', 'b', 'c']);
});
