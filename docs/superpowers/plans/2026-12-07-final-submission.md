# Final Council Submission Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** a sealed-ready SEP490 package. It contains:
- Reports 1–7 (`.docx` + `.pdf`) and the workbooks;
- the corrected diagrams on Drive;
- a new Canva defense deck;
- a submission folder laid out per the council's rules.

All of it matches the code on `origin/main`.

**Architecture:** reuse the `tools/docs` pipeline of branch `docs/reports-r18`, on branch `docs/final-submission` in worktree `D:\Projects\CampusStay\reports-r18`. The pipeline is: generators → `data/*.json` → `src/*.md` → Word COM into the templates → `.pdf`, then the checks.

The work runs in this order:
1. Port the hand edits found on Drive into the pipeline, so a rebuild loses nothing.
2. Add the figure links and the upright-image rule to the build.
3. Refresh the data from `main`, update diagrams and text, then build and check.
4. Make the deck in Canva.
5. Assemble the submission folder.

**Tech Stack:**
- Node 20+ (`node --test`), PowerShell 5.1;
- Word and Excel through COM, Maven, Flutter, Docker;
- the built-in browser (`embed.diagrams.net`, the ELK layout);
- the Drive and Canva connectors.

**Spec:** `docs/superpowers/specs/2026-12-07-final-submission-design.md` (approved 07/12/2026, with Phase 0b and the upright-images rule added the same day).

## Global Constraints
- Source of truth: code and git history on `origin/main`. Project facts not in the code come from the memory file "Calendar, meetings, roles". Weeks 1–6 follow the user's frame:
  - weeks 1–2: topic analysis with the mentor;
  - weeks 2–4: Figma, business analysis, technology choice;
  - weeks 4–6: environment setup, splitting the work, settling the business rules.
- Never invent words of a real person. Supervisor remarks, the Q&A answers and the meeting minutes may stay empty (the user, 07/12/2026).
- Do only what the user allowed; report every action. Allowed:
  - run ST-01…ST-16 on production and rate the AI assistant;
  - build and check locally.

  Ask the user first for anything else, especially deleting files and any production write outside ST-01…16.
- I never type a password. Production sign-ins for ST-01…16 and the assistant rating are done by the user in the built-in browser.
- English documents. Glossary words as in `backend/CLAUDE.md`.
- Cover date: "Ho Chi Minh City, December 2026" (`COVER_PLACE_DATE` in `build.mjs`). The cover title as on Drive ("CAPSTONE PROJECT REPORT").
- Images upright, never turned. No `-r.png` anywhere.
- Every hyperlink to a diagram has the form `https://drive.google.com/file/d/<id>/view?usp=drive_link`, with `<id>` taken from `tools/docs/data/drive-ids.json`.
- Submission file names: `Word_Word.ext`, with no spaces, no special characters and no group code (rules 3 and 4).
- Commits: `docs: …` with the Co-Authored-By trailer, on `docs/final-submission`. Only the user merges into `main` (the final PR is opened, not merged).
- Never read or commit secrets (`google-services.json` is copied with `cp`, never read).

## Review Focus
1. A Drive hand edit that is reworded, not just moved, so the port check flags it as missing and the porter "fixes" it by dropping the meaning. Each exception needs a reason a reviewer can check.
2. A figure number in a "Figure N shows" sentence that differs from Word's own caption number. md2html counts figures; Word numbers them with SEQ fields. A test pins equal counting on a document with tables between the figures.
3. A `.drawio` overwritten through `G:` that gets a **new** Drive ID. Drive for Desktop can replace a file instead of updating it, and every link to it would break. Re-read the IDs after the push and diff them against `drive-ids.json`.
4. Numbers quoted in prose, slides or tables, such as "353 endpoints" or "TC count", that the generators do not own. `check-all.mjs` only knows its labels, so the slide text check must reuse `numberDiffs` (Task 14).
5. A wide diagram that is now upright but unreadable, with text under about 7 pt at page width. Task 7 re-lays it out top-to-bottom, and Task 13's visual pass checks each figure.

---

### Task 1: Inputs on the branch
**Files:**
- Modify: the branch (merge of `origin/main`)
- Create: `tools/docs/build/drive-ref/<Name>.docx` (git-ignored copies of the 7 Drive reports and the 3 workbooks, untouched)
- Create: `tools/docs/build/data-before/` (copy of `data/*.json` before the refresh)

- [ ] Step 1: `git fetch origin && git merge origin/main` on `docs/final-submission`. Conflicts in `docs/` take the branch side; conflicts in code take `origin/main`.
  - Expected: a clean merge commit.
  - Record the `origin/main` hash as the **code commit** in the ledger.
- [ ] Step 2: copy the 7 reports and the workbooks from `G:\My Drive\DATN-FA26SE260-GFA26SE104 CampusStay\SEP490_Report\` into `build/drive-ref/` (read-only reference). Also copy `data/` to `build/data-before/`.
- [ ] Step 3: commit (merge only; `build/` is ignored). Check with `git check-ignore tools/docs/build/drive-ref`. Expected: ignored.

### Task 2: Drive ID map
**Files:**
- Create: `tools/docs/data/drive-ids.json`. Shape: `{ "<NN_Folder>/<file>.drawio": "<driveFileId>" }`.
- Create: `tools/docs/gen/drive-ids.test.mjs`

**Interfaces:** Produces `drive-ids.json`, used by Tasks 4, 7 and 13.

- [ ] Step 1: write the test `everyDiagramHasAnId`:
  - every `docs/Diagrams/**/*.drawio` has a key;
  - every key has a file;
  - every value matches `/^[A-Za-z0-9_-]{20,}$/`.
- [ ] Step 2: `node --test tools/docs/gen/drive-ids.test.mjs`. Expected: FAIL, the file is missing.
- [ ] Step 3: fill `drive-ids.json` from the Drive connector:
  - `search_files` with `parentId = '<folder id>'` for each of the 11 folders under Diagrams, paging until empty;
  - keep `title` ending `.drawio`.
- [ ] Step 4: run the test. Expected: PASS (112 keys).
- [ ] Step 5: commit `docs: Drive ids of the diagrams`.

### Task 3: Port check tool
**Files:**
- Create: `tools/docs/port-diff.mjs`, `tools/docs/port-diff.test.mjs`
- Create: `tools/docs/src/port-exceptions.json`. Shape: `{ "<Name>": [{ "line": "...", "why": "..." }] }`.

**Interfaces:**
- `paragraphs(docxPath): string[]`: the text of every `w:p`, from the XML (the zip is read with `unzip -p`).
- `normalize(line): string`, which:
  - drops trailing TOC page numbers;
  - turns `Figure \d+` / `Table \d+` into `Figure #` / `Table #`;
  - folds whitespace;
  - maps `‑` (U+2011) to `-`.
- CLI: `node tools/docs/port-diff.mjs <Name>` compares `build/drive-ref/<Name>.docx` with the built `docs/SEP490_Report/<template>.docx`.
  - It prints the Drive-only normalized lines that are not in the exceptions.
  - Exit 1 if there are any.

- [ ] Step 1: tests:
  - `normalize('I. Record of Changes13') === 'I. Record of Changes'`;
  - `normalize('Figure 38 shows the x (a.drawio).') === 'Figure # shows the x (a.drawio).'`;
  - `normalize('UC‑07') === 'UC-07'`;
  - `driveOnly(['a','b'], ['a'], []) ` deep-equals `['b']`;
  - with an exception for `'b'` the result is `[]`.
- [ ] Step 2: `node --test tools/docs/port-diff.test.mjs`. Expected: FAIL.
- [ ] Step 3: implement. Step 4: tests PASS.
- [ ] Step 5: run it on Report3 against the current build. Expected: exit 1 with the list (the size of the work for Task 5). Save the count per report in the ledger.
- [ ] Step 6: commit.

### Task 4: Figure links and upright images in the build
**Files:**
- Modify: `tools/docs/pipeline/md2html.mjs` (lines 60–80: remove the `-r.png` choice; add the link sentence)
- Modify: `tools/docs/pipeline/drawio.mjs:7,65` (stop writing `-r.png`)
- Modify: `tools/docs/build.mjs:22` (`COVER_PLACE_DATE = 'Ho Chi Minh City, December 2026'`), plus the cover title replacement taken from the Drive version
- Test: `tools/docs/pipeline/refs.test.mjs` (add cases)

**Interfaces:**
- Consumes `drive-ids.json`.
- After every image whose source is `Diagrams/<path>.png`, md2html emits the paragraph `Figure <n> shows <caption, first letter lower-case> (<file>.drawio).`.
  - `<file>.drawio` is a hyperlink to `https://drive.google.com/file/d/<id>/view?usp=drive_link`.
  - `<n>` is the running figure count of the document, the same order Word's SEQ Figure field uses.
  - The wording follows the Drive sentences. The exact form is confirmed in Task 5 against the Drive lines.

- [ ] Step 1: tests:
  - `figureLink('05_ERD/erd-auth.png', 'Logical ERD of the auth tables', 10, ids)` returns HTML containing `Figure 10 shows the logical ERD of the auth tables (` and `href="https://drive.google.com/file/d/<id of 05_ERD/erd-auth.drawio>/view?usp=drive_link"`;
  - `md2html` of a document with `![](Diagrams/x/wide.png)` never contains `-r.png`;
  - figures counted 1, 2, 3 across a table in between.
- [ ] Step 2: run. Expected: FAIL. Step 3: implement. Step 4: PASS.
- [ ] Step 5: commit `docs: figure links from drive-ids, upright images, December cover`.

### Task 5: Port the Drive hand edits (still on the old data)
**Files:** Modify `tools/docs/src/*.md`, `tools/docs/src/*.mjs` (table generators, e.g. one merged message table with a Context column), `src/changes.json`, `src/port-exceptions.json`.

Data stays as in `build/data-before`, so the diff shows only hand edits.

- [ ] Step 1: per report (order Report3, Report4, Report5, Report6, Report1, Report2, Report7):
  1. `node tools/docs/build.mjs <Name>`;
  2. `node tools/docs/port-diff.mjs <Name>`;
  3. port each listed line into the source that produces it. Record of Changes rows from Drive go to `changes.json` with their original date and author.
- [ ] Step 2: repeat until each report exits 0. An exception is allowed only for a line that is not content (a page artefact) or that Phase 1 will rewrite anyway, with that reason.
  - Expected: `port-diff` exit 0 for all 7.
  - `check-docx.ps1` passes, as part of the build.
- [ ] Step 3: commit per report `docs(<n>): port the Drive hand edits`.
- [ ] Step 4: report to the user how many lines were ported and every exception.

### Task 6: Refresh the data from main
**Files:** `tools/docs/data/*.json`; create `tools/docs/build/delta.md` (ignored).

- [ ] Step 1: in `backend/`, `mvn -o verify` (JUnit XML for `tests.json`). Expected: BUILD SUCCESS.
- [ ] Step 2: in `mobile/`, `flutter pub get && flutter test --machine > ../tools/docs/build/flutter.json`. Expected: all pass.
- [ ] Step 3: `node tools/docs/gen/run.mjs all` then `node --test tools/docs/gen/`. Expected: PASS.
- [ ] Step 4: write `build/delta.md`. It lists:
  - `facts.json` old → new;
  - endpoints, permissions, states, messages and screens added and removed (`build/data-before` vs `data`).

  This is the checklist for Tasks 7–12.
- [ ] Step 5: commit `docs: data from main <code commit>`.

### Task 7: Diagrams
**Files:**
- `docs/Diagrams/**`
- `tools/docs/diagrams/transitions.json`, `student-goals.json`, `drawn.mjs`
- `tools/docs/data/drive-ids.json` (new diagrams)

- [ ] Step 1: `node tools/docs/diagrams/build.mjs --check`. Expected: FAIL listing the differences. Fix `transitions.json` and the models until it exits 0.
- [ ] Step 2: re-layout the generated diagrams (ERD, state machines, use cases, screen flows, package, ports) with `drawio.mjs layout build/models.json`. Wide ones use ELK direction DOWN.
- [ ] Step 3: review the drawn diagrams against the code and `delta.md`:
  - 21 sequences, 8 activities, context, architecture, entities, feature tree;
  - fix each one that differs.

  Add the new ones, at least:
  - `07_Sequence/seq-22-self-check-out.drawio`;
  - `09_Activity/act-two-rounds.drawio`;
  - a mover check-out where it is a separate flow.

  `drawn.mjs` names the methods they cite, and the check proves they exist.
- [ ] Step 4: `drawio.mjs export` (built-in browser at `http://localhost:4318/`). Expected: "done", one `.png` per `.drawio`, no `-r.png`.
- [ ] Step 5: push to Drive:
  1. `powershell -File tools/sync-docs.ps1 -Push` (preview), then with `-Apply` once the preview shows only the Diagrams changes;
  2. read the IDs again (Task 2, step 3) and diff them against `drive-ids.json`. Expected: old IDs unchanged.
  3. Add the new files' IDs. A changed ID is a stop: report it.
- [ ] Step 6: list the old `-r.png` files and ask the user before removing them (Drive trash).
- [ ] Step 7: commit `docs: diagrams match <code commit>`.

### Task 8: Report 3 (SRS) content
**Files:** `src/Report3.md`, `src/_r3-*.md` and their generators.

- [ ] Step 1: every row of `delta.md` that concerns requirements is covered. In particular:
  - two rounds and Not placed;
  - ADR-34 (no extension, end of stay or stay length; every Term uses every Room);
  - one room change or swap, no swap board;
  - self check-out, movers, damage attribution;
  - debt rules and next-Term debtors;
  - HttpOnly cookie (ADR-32), free allowance, late check-in to the check-in end, the resident-only reopen.

  Each claim cites its code in a source comment.
- [ ] Step 2: `grep -niE "extension|end of stay|waitlist|swap board|Round[- ]2 offer|at the desk" src/Report3.md src/_r3-*.md`. Expected: only lines that say these are gone.
- [ ] Step 3: `node tools/docs/build.mjs Report3` and `node tools/docs/check-all.mjs`. Expected: both exit 0.
- [ ] Step 4: add a Record of Changes row (07/12/2026, M, Lê Thành Minh Trung, "Final submission: …"). Commit.

### Task 9: Report 4 (SDD) content
Same steps as Task 8 for `src/Report4.md` and `_r4-*`: architecture (cookie sessions), database (new tables and columns from `schema.json`), detailed design per changed flow, figure list. Expected: `build.mjs Report4` and `check-all.mjs` exit 0. Commit.

### Task 10: Report 5 and its workbooks; system tests; assistant rating
**Files:** `src/Report5.md`, `_r5-*`, `build/testcases.json`, `docs/SEP490_Report/Report5_Test Report.xlsx`, `Report5_Unit Test.xls`, `docs/Screenshots/st-*.png`.

- [ ] Step 1: test counts and results from `tests.json`; new TC ids (for example TC-OPS-709, TC-REQ-529, TC-INV-036, TC-CFG-652) appear.
- [ ] Step 2: run ST-01…ST-16 on production in the built-in browser.
  - The user signs in to each account asked for.
  - One screenshot per result in `docs/Screenshots/st-NN.png`; mark Passed or Failed.
  - A failure is reported to the user, not fixed here.
- [ ] Step 3: assistant rating on production:
  - 30 questions from `backend/src/main/resources/assistant/guide_en.md` and `guide_vi.md` (15 each), saved in `tools/docs/src/assistant-questions.json`;
  - mark each answer correct or wrong against the guide, and put the count in Report 3 §4.2.7.
- [ ] Step 4: `node tools/docs/build.mjs Report5`, then `check-all.mjs`. Expected: exit 0.
- [ ] Step 5: open both workbooks once and check that the "System tests" sheet holds the 16 results. Commit.

### Task 11: Report 6 and screenshots
- [ ] Step 1: local stack (dev profile: Docker db and mail, the API on :8080, `npm run dev` in `web/`). Create a Family Day and plan a week on it so those pages are not empty.
- [ ] Step 2: `node tools/docs/screenshots.mjs` (all stages). Add `screenshots.json` entries for new screens: self check-out, Not placed choice, next-Term debtors, check-out verification.
- [ ] Step 3: `src/Report6.md` describes today's flows. The APK install steps match Task 15's build.
- [ ] Step 4: `build.mjs Report6`, `check-all.mjs`. Expected: exit 0. Commit.

### Task 12: Reports 1, 2, 7 and the progress workbooks
- [ ] Step 1: Report 1 scope and features, and Report 2 schedule and roles, follow `delta.md`.
- [ ] Step 2: weekly report:
  - weeks 1–6 written from the user's frame;
  - weeks 7 onward from `history.json`, through `pipeline/fill-weekly.ps1`;
  - "Next Week Plan" from the next week;
  - supervisor fields left empty.
- [ ] Step 3: Project Tracking: WBS and Issues from the data. The Q&A answers are left empty.
- [ ] Step 4: Report 7 = Reports 1–6 parts plus its own sections. `build.mjs Report1 Report2 Report7`, `check-all.mjs`. Expected: exit 0. Commit.

### Task 13: Whole-set checks and publish to Drive
**Files:** create `tools/docs/check-links.mjs` and `check-links.test.mjs`.

**Interfaces:** `docLinks(docxPath): {id, text}[]` reads `word/_rels/document.xml.rels` and the `w:hyperlink` text.

- [ ] Step 1: test: on a fixture docx with two links, `docLinks` returns both IDs. Run it and see it FAIL, implement, then PASS.
- [ ] Step 2: `node tools/docs/check-links.mjs` on all 7 reports. Expected, exit 0 when:
  - every Drive ID is a value in `drive-ids.json`;
  - the link text equals the `.drawio` name of that ID;
  - every diagram figure has its link.
- [ ] Step 3: rebuild all (`build.mjs Report1 … Report7`), then `check-all.mjs` and `port-diff.mjs` for each report. In each `port-diff` exception list only lines changed on purpose in Tasks 8–12 remain, and each carries its reason. Expected: exit 0.
- [ ] Step 4: visual pass of every PDF page (`pdf-pages.ps1` to images; read them). Check:
  - TOC and the lists of figures and tables;
  - captions: figures below, tables above;
  - no image turned, overflowing or unreadable;
  - no table cut badly;
  - the December cover.

  Fix, rebuild, repeat.
- [ ] Step 5: `sync-docs.ps1 -Push` preview, then `-Apply`. Read the report files on Drive back and compare sizes and dates.
- [ ] Step 6: commit.

### Task 14: Defense deck in Canva
- [ ] Step 1: `copy-design` of `DAHcFJ1kijk` → title "CampusStay FPT - Defense". The old deck stays untouched.
- [ ] Step 2: build the outline of the spec (about 22 pages). Each page reuses the old page of its kind as layout.
  - Text comes from the reports.
  - Numbers come from `facts.json`.
  - Diagrams come from the new PNGs, uploaded as Canva assets.
  - The timeline has no "extend" step; it shows two rounds and self check-out.
- [ ] Step 3: per page, show the user the preview thumbnail. Save (`commit`) only after the user approves.
- [ ] Step 4: number check: read the deck's text with `read-design` and run `numberDiffs` from `check-all.mjs` on it against `facts.json`. Expected: no differences.
- [ ] Step 5: `export-design` as `pptx` and `pdf` into `D:\Projects\CampusStay\submission\Slides\` as `Defense_Presentation.pptx` and `Defense_Presentation.pdf`.

### Task 15: Submission folder and hand-off
**Files:** `D:\Projects\CampusStay\submission\` (outside the repo): `FinalThesis_Reports\`, `Slides\`, `Others\`, `ProgressReports\`, `README.md`.

- [ ] Step 1: copy the built files with the names of the spec (`Report1_Project_Introduction.docx` …). Check with `ls -R | grep -E ' |GFA26SE104|FA26SE260'`. Expected: no match.
- [ ] Step 2: Others:
  - `Source_Code.zip` (`git archive` of the merge commit once the user merges, or of the code commit until then);
  - `Database_Schema.sql` (`pg_dump --schema-only` of the test container migrated to the last migration);
  - `Diagrams.zip`;
  - `Postman_Collection.zip`;
  - `CampusStay_Student.apk`. Build it in `mobile/`: copy `google-services.json` from `../../master-fix/mobile/android/app/` with `cp`, then `flutter build apk --release`. Install it on the test phone and sign in once (the user signs in) before copying.
- [ ] Step 3: ProgressReports: `Progress_Reports.zip` holding `Project_Weekly_Report.xlsx` and `Project_Tracking.xlsx`. Check: under 500 MB, one archive.
- [ ] Step 4: `README.md` in Vietnamese for the representative: which file goes into which slot, and rule 6 (download each file after upload and open it).
- [ ] Step 5: open the PR `docs/final-submission` → `main`; do not merge it. Report to the user in one message:
  - what changed per report;
  - port exceptions;
  - ST-01…16 and the assistant results;
  - the empty fields left for the team (supervisor remarks, Q&A answers, minutes, Acknowledgement sentence, week-7 boundary, Report 5 walkthrough sentence);
  - the PR link.
