# Final submission to the council — design

Date: 07/12/2026. Owner: Lê Thành Minh Trung (leader). Status: draft, waiting for the user's approval.

## Intent
The SEP490 package is submitted once to the council and then **sealed**: nothing can change after the upload. Every document, diagram and slide must describe the system as it runs on `main` today. Since the documents were last built (25–26/11, Report3 and Report5 on 04/12), `main` changed a lot. The changes include:
- two assignment rounds and the Not placed status;
- no extension, end of stay or stay length, and every Term uses every Room (ADR-34);
- one room change or swap per Term, with no swap board;
- self check-out, movers checking out of their old Room, and damage charged to whoever made it;
- debt blocking Applications, room changes and swaps, and the Managers' next-Term debtors list;
- web sessions in an HttpOnly cookie (ADR-32) and the free Utility allowance.

The sources still hold about 29 mentions of "extension", 29 of "waitlist" and 7 of "swap board", and nothing yet describes self check-out.

## Goals
1. Reports 1–7 (`.docx` + matching `.pdf`) and the workbooks match the code on `origin/main` at one fixed commit (the "submission commit").
2. Every diagram that differs from the code is corrected in its `.drawio`, re-exported to PNG, and written over the same file on Drive. Missing diagrams are added.
3. Every hyperlink in the documents opens the right `.drawio` on Drive.
4. A new defense deck in Canva, in the style of the old deck, with fully new content. It is exported to PPTX and PDF.
5. A submission folder laid out per the council's 8 rules, ready for the representative to upload.

## Non-goals
- No code change. A mismatch found while documenting is reported to the user, not fixed in this work.
- The Topic and Review 2 (BM01–BM04) forms are not rebuilt; they are not part of this submission.
- No Vietnamese translation of the reports: they stay in English, as before.

## Anti-goals (a failure even if everything "works")
- A number in one report differs from the same number in another, or from the slides (for example endpoint or test counts).
- A `.pdf` differs from its `.docx`.
- A hyperlink opens a file that is not public ("Request access") or a wrong or older diagram.
- A file name breaks a council rule, or a file lands in the wrong folder.
- Content from the old documents survives where the code no longer does it.
- The school templates' layout regresses. Today they already have:
  - justified text;
  - a table of contents, a list of figures and a list of tables;
  - figure captions below and table captions above;
  - hyperlinks to the diagrams.

## Constraints
- **Source of truth:** the code and git history on `origin/main` (decision of 23/11/2026). Project facts not in the code (calendar, meetings, roles, team) come from the memory file "Calendar, meetings, roles" and stay as the user gave them.
- **Drive is the documents' home:**
  - `G:\My Drive\DATN-FA26SE260-GFA26SE104 CampusStay\` (Drive for Desktop);
  - the repo's `docs/` is a mirror (`tools/sync-docs.ps1`);
  - mentor reference files and mentor-only forms never go to Drive or the repo.
- **Council rules** (screenshots of 07/12/2026):
  1. Final Thesis, Slides and Others take up to 2 GB per file. Progress reports take one archive at a time (`.zip`, `.rar`, `.7z`), at most 500 MB.
  2. One representative submits.
  3. File names have no special characters or spaces (`Present_Order.pdf`).
  4. File names do not contain the group code.
  5. Nothing changes after the supervisor approves, the secretary confirms or the deadline passes.
  6. Download each file after upload to check it.
  7. Folders (the portal shows four upload slots):
     - "Final Thesis + Reports": the thesis and reports;
     - "Slides": the presentation;
     - "Others": database, code and the rest;
     - "Progress reports": one archive at a time.
  8. "Final Thesis + Reports" accepts doc, docx, pdf, xls, xlsx, jpg, jpeg, png, gif, pptx, txt, odt, ods and ppt. Other types go to "Others".
- **Tools on this machine:**
  - Word and Excel (COM) for building and PDF export;
  - Node, Docker and Maven;
  - the built-in browser for `embed.diagrams.net`, since there is no draw.io desktop;
  - the Canva connector for the deck.
  - No python-docx and nothing new installed.

## Approaches
**Documents.**
- **(Chosen) Reuse the existing pipeline** on branch `docs/reports-r18`:
  - `tools/docs/gen` reads the code into `data/*.json`;
  - `src/*.md` holds the text;
  - `build.mjs` fills the templates through Word and exports the PDF;
  - `check-docx.ps1` and `check-all.mjs` check the result;
  - `pipeline/drawio.mjs` exports the diagrams.

  It already produced the current documents and their layout, so the layout is kept by construction, and numbers come from generated data rather than typing.
- (Rejected) Editing the Drive `.docx` files by hand in Word: Report7 repeats Reports 1–6, so every edit would have to be made twice, and counts would drift.
- (Rejected) Rebuilding from scratch: it throws away a layout the user is satisfied with.

**Slides** (the user chose A on 07/12/2026).
- **(Chosen) A new Canva design.** It copies the old deck "CampusStay FPT - Review 3" (`DAHcFJ1kijk`) only to keep its theme, fonts, campus photos and page furniture. Every page's content is rewritten, and pages are added, removed or reordered as the new outline needs.
  - Diagrams are PNGs exported from the new `.drawio` files and uploaded as Canva assets.
  - The deck is exported to PPTX and PDF.
- (Rejected) A PowerPoint deck generated by code: the font risk on the council's PC, and the team could no longer edit it in Canva.
- (Rejected) An HTML deck: hard for the team to edit and present.

## The how, as decided
### Phase 0: freeze and refresh the inputs
- Branch `docs/final-submission` from `docs/reports-r18`. Merge `origin/main` into it so the pipeline sees today's code.
- The submission commit is the `main` HEAD at that moment (`6f63ce20` or later). Report7 and the slides quote it.
- Run `node tools/docs/gen/run.mjs all` with a fresh `mvn -o verify` and `flutter test` behind it. This refreshes:
  - `facts.json`: endpoints, migrations, screens, tests;
  - `endpoints.json`, `permissions.json`, `states.json`, `messages.json`, `schema.json`, `tests.json`, `history.json`.
- Diff the old and new data. The diff is the checklist of what each report must change.

### Phase 0b: bring the Drive hand edits into the pipeline (user chose approach A, 07/12/2026)
Finding of 07/12/2026: the documents on Drive are **not** the pipeline's output. After the build, someone edited them directly; no script in the project did it. The edits include:
- hyperlinks to the `.drawio` files (Report3 19, Report4 80, Report6 8, Report7 110);
- about 108 sentences "Figure N shows … (<name>.drawio)", with the figures renumbered;
- content changes, for example in Report3: the 28 message tables merged into one (MSG001–MSG677), a Context column added, 9 entities added, with their Record of Changes rows;
- a cover reading "CAPSTONE PROJECT REPORT" and "October 2026".

Rebuilding straight from the pipeline would lose them. So, before any new content:
- **Port:** diff each Drive `.docx` (text and structure) against the pipeline's build. Every Drive-only edit is ported into `src/*.md`, the generators or the build options.
- **Links, automatic:** `data/drive-ids.json` maps each `.drawio` path to its Drive file ID, read through the Drive connector. The build adds the "Figure N shows … (<name>.drawio)" sentence with its hyperlink after every diagram figure, so a renumbering never breaks a link.
- **Port check:** a rebuild of the *current* code must reproduce every Drive-only line, except lines listed in `tools/docs/build/port-exceptions.md` with the reason each was dropped (for example a TOC page number). Only then does Phase 1 start.
- **The cover's date** becomes "December 2026" in every report (`COVER_PLACE_DATE`). The cover title follows the Drive version.

### Images upright (user decision, 07/12/2026)
Every image stands upright on the page, however wide or tall it is: no turned copies.
- `md2html.mjs` stops using `<name>-r.png`, and `drawio.mjs` stops writing them. Old `-r.png` files are removed from `docs/Diagrams` and from Drive only after the user confirms the list (Drive trash, not permanent).
- A diagram too wide to read at page width is laid out again top-to-bottom (ELK direction DOWN for generated ones; rearranged by hand for drawn ones) rather than turned.
- Check: no `-r.png` is referenced by any built document, and every image's width fits the text width.

### Phase 1: content
For each `src/*.md` (Reports 1–7 and the `_r3-*`, `_r4-*`, `_r5-*` parts):
- Remove what the code no longer does: extension, end of stay, waitlist, swap board, Round-2 offers, desk-only check-out, Staff/Manager moves.
- Write what is new, from the code: two rounds and Not placed; self check-out and the settlement; movers; damage attribution; debt rules; next-Term debtors; the HttpOnly cookie; the free allowance; late check-in to the check-in end.
- Each claim cites its code in a source comment, as the pipeline already does.

Also:
- **Record of Changes:** a new dated row per report (07/12/2026, "Final submission: …").
- **Report7:** keep it consistent with Reports 1–6 by construction (it includes the same parts).
- **Weekly and tracking workbooks:** add the weeks since the last build from git history and the meeting facts.

### Phase 2: diagrams (112 `.drawio` in 11 folders on Drive)
- Check each diagram against the code. The ERD, state machine, sequence, use case, activity and class diagrams come from the generators where `tools/docs/diagrams` builds them; the rest are compared by hand.
- A diagram that differs is edited in its `.drawio` on `G:`, which keeps the same Drive file ID, so existing hyperlinks still work. Its PNG is re-exported through `pipeline/drawio.mjs` and written over the old PNG.
- A new diagram, for example the self check-out sequence or the two-round activity, is created on Drive. Its file ID comes from the Drive connector and its hyperlink is added to the report.
- Every link target is checked to be shared as "anyone with the link can view". Checked 07/12/2026: the `.drawio` files are "anyone with the link" (UNLISTED), inherited from their folders, so a new file in those folders is shared the same way with no sharing change.

### Report 6 screenshots (builder's call)
Retaken: the UI changed (swap board gone, self check-out new). `tools/docs/screenshots.mjs` drives a local stack (dev profile, demo stages, the dev seed's own accounts), never production. The Family Day and week-schedule pictures get data created on the local stack first.

### Phase 3: build and check
- `node tools/docs/build.mjs Report1` … `Report7`, then the test workbooks. Word updates the TOC and the lists of figures and tables, then exports the PDF.
- Checks:
  - `check-docx.ps1` (headings, TOC, Record of Changes, no placeholders);
  - `check-all.mjs`;
  - a new link check: every hyperlink resolves to a Drive file of type `.drawio`, readable without signing in;
  - a numbers check: the counts quoted in Reports 1–7 and the slides equal `facts.json`;
  - a visual pass of every PDF page, checking captions, tables cut across pages and images.
- Then copy the built files to Drive and the repo mirror (`tools/sync-docs.ps1`).

### Phase 4: slides (Canva)
Outline (about 22 pages, English, 16:9). Each page reuses the old page of the same kind as its layout:
1. Title
2. About us
3. Context
4. Problem and solution
5. System architecture
6. Technology stack
7. Actors and key features: Student, Staff, Manager and Admin (four pages)
8. Assignment engine with two rounds
9. Term timeline, with no extension
10. Workflows (swimlanes from the new activity diagrams):
    - registration and Deposit;
    - two-round assignment and Balance;
    - check-in and door code;
    - stay: maintenance, Utility and debt;
    - next Term: room change or swap, and fees;
    - self check-out and settlement.
11. Quality: tests and CI
12. Challenges
13. Conclusion and future work
14. Q&A
15. Thank you

- Numbers on slides come from `facts.json`.
- Each page is previewed. The user approves before the Canva design is saved, as the Canva connector requires.
- Export PPTX and PDF.

### Phase 5: the submission folder
Built locally at `D:\Projects\CampusStay\submission\` (outside the repo), with names in `Word_Word` form, no spaces, no group code.

**FinalThesis_Reports/**
- `Report1_Project_Introduction.docx` + `.pdf`
- `Report2_Project_Management_Plan.docx` + `.pdf`
- `Report2_Project_Schedule.pdf` (rebuilt from the schedule data; the `.pod` is the school's ProjectLibre sample and ProjectLibre is not installed, so the `.pod` is **not** submitted: builder's call)
- `Report3_Software_Requirement_Specification.docx` + `.pdf`
- `Report4_Software_Design_Document.docx` + `.pdf`
- `Report5_Test_Documentation.docx` + `.pdf`
- `Report5_Test_Report.xlsx`
- `Report5_Unit_Test.xls`
- `Report6_Software_User_Guides.docx` + `.pdf`
- `Report7_Final_Project_Report.docx` + `.pdf`

**Slides/**
- `Defense_Presentation.pptx` + `.pdf`

**Others/**
- `Source_Code.zip` (`git archive` of the submission commit)

**Submission commit (builder's call):** `docs/final-submission` is merged into `main` through a PR (owner bypass, as every merge in this project) once Phases 1–4 are done; that merge commit is the submission commit. Its `docs/` holds the final documents, so the code archive and the documents agree. Report7 and the slides quote the code commit the documents were generated from; the doc-only merge after it changes no code.
- `Database_Schema.sql` (`pg_dump --schema-only` of a migrated database)
- `Diagrams.zip` (all `.drawio` + `.png`)
- `CampusStay_Student.apk`: a release build pointed at production, built the way the phone-tested APKs were built in this project (`google-services.json` copied in, never read), and installed on the test phone to check sign-in before it goes in (builder's call)
- `Postman_Collection.zip`

**ProgressReports/**
- `Progress_Reports.zip`, holding `Project_Weekly_Report.xlsx` and `Project_Tracking.xlsx`.

Plus a README for the representative: which file goes into which folder, and rule 6 (download and check each file after upload).

The pipeline keeps building to the template names on Drive, so the existing links between documents are not broken. The renamed copies exist only in the submission folder.

## Left to the builder
- The order of work inside Phase 1 (per report or per topic) and the wording of each section, within the constraints above.
- Which diagrams are generated and which are hand-edited, decided per diagram after the Phase 0 diff.
- How the link and number checks are written (small Node scripts next to `check-all.mjs`).

## The user's answers (07/12/2026)
- **No deadline:** work until it is done, as early as possible without lowering quality. Nothing is cut.
- **No code freeze:** only the user merges into `main`, and they keep it steady during this work. If `main` moves anyway, Phase 0's data is regenerated and the diff re-checked before the build.
- **TEAM-TODO items:**
  - **Allowed, report fully:**
    - run the 16 system tests ST-01…ST-16 on production with the demo stages, keeping a screenshot of each result;
    - rate the AI assistant on a fixed question set of about 30 questions in both languages.
    Nothing else is done on production or anywhere else without the user knowing and allowing it.
  - **Weekly report, weeks 1–6:** the builder writes realistic content within this frame from the user:
    - weeks 1–2: topic analysis and clarifying the topic with the mentor;
    - weeks 2–4: Figma design, business analysis, choosing the technology;
    - weeks 4–6: development environment setup, splitting the work, settling the business rules.
    "Next Week Plan" follows from the next week's content.
  - **Not invented (builder's call):** words attributed to a real person stay empty unless the user supplies them, since the package presents them as genuine records. These are the supervisor's remarks, the Q&A sheet's answers by the supervisor, and meeting minutes and attendance. They are listed for the user at the end.
  - Also listed for the user to confirm:
    - the week-7 implementation boundary;
    - the Acknowledgement sentence;
    - the Report 5 sentence about walkthroughs before each review.
- **Asking during the work:** the user answers questions as they come; ask instead of guessing.

## Still open (asked when reached)
- The defense date, if known (the documents say "December 2026").
