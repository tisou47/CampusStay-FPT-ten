| Level | Tests | How they run |
|---|---|---|
| Unit (backend) | 103 | mvn test: one class alone, fakes and stub HTTP servers, no database |
| Integration (backend, Testcontainers) | 665 | mvn verify: the whole Spring application against PostgreSQL 17 in a container, requests through MockMvc |
| Web (node:test) | 33 | npm test in web/: the pure functions of src/lib |
| Mobile (Flutter test) | 71 | flutter test in mobile/: widgets and logic |
