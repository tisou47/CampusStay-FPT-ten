# Defend 1.1: what goes into each upload slot

This README is for the representative and is not uploaded.

Council rules that apply to every file:
- No spaces, no special characters and no group code in file names.
- Final Thesis, Slides and Others: at most 2 GB per file.
- Progress reports: one archive (.zip/.rar/.7z) of at most 500 MB.
- One representative submits.
- Download each file after upload and open it to check it.
- Nothing changes after the supervisor approves, the secretary confirms or the deadline passes.

| Portal slot | Local folder | File | Status |
|---|---|---|---|
| Final Thesis + Reports | `1_FinalThesis_Reports` | `Report1_Project_Introduction.docx` + `.pdf` | final 07/12/2026 |
| | | `Report2_Project_Management_Plan.docx` + `.pdf` | final 07/12/2026 |
| | | `Report2_Project_Schedule.pdf` | final (the `.pod` is not submitted) |
| | | `Report3_Software_Requirement_Specification.docx` + `.pdf` | final 07/12/2026 |
| | | `Report4_Software_Design_Document.docx` + `.pdf` | final 07/12/2026 |
| | | `Report5_Test_Documentation.docx` + `.pdf`, `Report5_Test_Report.xlsx`, `Report5_Unit_Test.xls` | final 07/12/2026 (11 of 16 system tests run on production and passed; ST-07, ST-11…14 not run) |
| | | `Report6_Software_User_Guides.docx` + `.pdf` | final 07/12/2026 (screenshots from earlier builds) |
| | | `Report7_Final_Project_Report.docx` + `.pdf` | final 07/12/2026 |
| Slides | `2_Slides` | `Defense_Presentation.pdf` | exported from Canva 07/12/2026, 25 pages |
| Others | `3_Others` | `Source_Code.zip` | `git archive` of `main` 6f63ce20 (main unchanged on 07/12/2026) |
| | | `Diagrams.zip` | 116 `.drawio` + 116 `.png` |
| | | `Postman_Collection.zip` | collection + environments |
| | | `Database_Schema.sql` | `pg_dump --schema-only` (PostgreSQL 17) after all 146 Flyway migrations: 127 tables; checked 07/12/2026 by loading it into an empty PostgreSQL 17 (no error, re-dump equal) |
| | | `CampusStay_Student.apk` | release build, talks to production; signed with this machine's debug key (SHA-1 75:3A:…:1F:EE); checked 07/12/2026 on a Samsung SM-A125F (Android 10): installs over the earlier test build, opens, loads production data |
| Progress reports | `4_ProgressReports` | `Progress_Reports.zip` (`Project_Weekly_Report.xlsx` + `Project_Tracking.xlsx`) | weeks 7 onward from the history; weeks 1–6 and the supervisor fields left for the team |

Every file here is a copy. The sources keep their template names in `docs/SEP490_Report/`, so links between documents still work. Rebuild this folder after the last report build.
