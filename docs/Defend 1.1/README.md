# Defend 1.1: what goes into each upload slot

This README is for the representative and is not uploaded.

Council rules that apply to every file:
- No spaces, no special characters and no group code in file names.
- Final Thesis, Slides and Others: at most 2 GB per file.
- Progress reports: one archive (.zip/.rar/.7z) of at most 500 MB.
- One representative submits.
- Download each file after upload and open it to check it.
- Nothing changes after the supervisor approves, the secretary confirms or the deadline passes.

| Portal slot | Local folder | File | Status (07/12/2026) |
|---|---|---|---|
| Final Thesis + Reports | `1_FinalThesis_Reports` | `Report1_Project_Introduction.docx` + `.pdf` | draft: UC-05 wording still to update |
| | | `Report2_Project_Management_Plan.docx` + `.pdf` | draft: controller/endpoint counts still to update |
| | | `Report2_Project_Schedule.pdf` | draft (the `.pod` is not submitted) |
| | | `Report3_Software_Requirement_Specification.docx` + `.pdf` | rebuilt 07/12/2026 (removed state machines); content pass pending |
| | | `Report4_Software_Design_Document.docx` + `.pdf` | rebuilt 07/12/2026 (physical diagram from the schema); content pass pending |
| | | `Report5_Test_Documentation.docx` + `.pdf`, `Report5_Test_Report.xlsx`, `Report5_Unit_Test.xls` | built from the current tests; ST-01…16 run on production pending |
| | | `Report6_Software_User_Guides.docx` + `.pdf` | draft: screenshots pending |
| | | `Report7_Final_Project_Report.docx` + `.pdf` | rebuilt 07/12/2026; final content pass (Tasks 8–11) pending |
| Slides | `2_Slides` | `Defense_Presentation.pptx` + `.pdf` | **missing**: Canva deck not made yet |
| Others | `3_Others` | `Source_Code.zip` | `git archive` of `main` 6f63ce20; to redo at the submission commit |
| | | `Diagrams.zip` | 115 `.drawio` + 115 `.png` |
| | | `Postman_Collection.zip` | collection + environments |
| | | `Database_Schema.sql` | `pg_dump --schema-only` (PostgreSQL 17) after all 146 Flyway migrations: 127 tables; checked 07/12/2026 by loading it into an empty PostgreSQL 17 (no error, re-dump equal) |
| | | `CampusStay_Student.apk` | release build, talks to production; signed with this machine's debug key (SHA-1 75:3A:…:1F:EE); checked 07/12/2026 on a Samsung SM-A125F (Android 10): installs over the earlier test build, opens, loads production data |
| Progress reports | `4_ProgressReports` | `Progress_Reports.zip` (`Project_Weekly_Report.xlsx` + `Project_Tracking.xlsx`) | draft: final update pending |

Every file here is a copy. The sources keep their template names in `docs/SEP490_Report/`, so links between documents still work. Rebuild this folder after the last report build.
