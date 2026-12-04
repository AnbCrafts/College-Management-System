# API Enhancement & UI Integration Suggestions

> Generated during `CMS.Web` UI development & API integration. **No backend files were modified.**

## 1. Anonymous Tenant Resolution & Public Onboarding
- **`GET /api/v1/public/tenants/resolve`:** Currently accepts `?slug=` or `?collegeCode=`. Returning `primaryColorHex`, `logoPath`, and `officialEmail` directly in `TenantResolutionDto` would allow `CMS.Web` to render the branded college shell in a single round-trip without a second call to `GET /api/v1/institution-profile`.
- **`POST /api/v1/public/onboarding-requests`:** Supporting `multipart/form-data` (or a dedicated `POST /api/v1/public/onboarding-requests/upload-proof` endpoint) would allow colleges to upload UTR payment proof directly instead of passing a raw `paymentProofPath` string.

## 2. Authentication & Session Lifecycle
- **`POST /api/v1/auth/change-password`:** When a user with `mustChangePassword: true` updates their password, returning a fresh `AuthLoginResult` (or updated `mustChangePassword: false` flag) lets `CMS.Web` update the cookie claim without requiring a separate `/auth/me` call.
- **`GET /api/v1/auth/me`:** Including `tenantName` and `planCode` in `AuthenticatedUserDto` would let the authenticated top navbar display the college name and active plan badge without extra `institution-profile` calls.

## 3. Public Admissions & Masters
- **`GET /api/v1/masters/academic-years` & `GET /api/v1/masters/programs`:** Ensure both remain `[AllowAnonymous]` when `X-Tenant-Slug` is present so `/Admission/PublicApply` loads dropdowns cleanly for prospective students.
- **`GET /api/v1/admissions/applications`:** Adding a `GET /api/v1/admissions/summary` (counts by status) would power the filter-chip badges in the Registrar / Admissions queue without loading all pages.

## 4. Dashboard & Role-Specific Endpoints
- **`GET /api/v1/reports/dashboard`:** Currently geared toward `SA`/`MG`/`ACC`/`RG`. Adding dedicated lightweight summary endpoints (or role-scoped projections) for `HOD` (department compliance, pending marks/leaves), `EXC` (exam readiness), `LIB` (overdue/fines), and `WRD` (bed/seat occupancy) would give each role rich KPI cards on `/Dashboard`.
- **Hostel & Transport Capacity:** `HostelDto` exposes `GenderType` and `TotalCapacity` while room-level `occupiedBeds` lives on `HostelOccupancySummaryDto`. Exposing `occupiedBeds` directly on `HostelDto` avoids N+1 calls on the Hostel overview grid.

## 5. Exports & Printable A4 Documents
- **QuestPDF / ClosedXML Endpoints:** `GET /api/v1/reports/payroll-export/csv` returns binary CSV. Providing consistent binary PDF/Excel endpoints for Fee Receipts, Hall Tickets, Grade Cards, and Tally XML (with `Content-Disposition: attachment`) will simplify direct browser downloads from `CMS.Web`.
