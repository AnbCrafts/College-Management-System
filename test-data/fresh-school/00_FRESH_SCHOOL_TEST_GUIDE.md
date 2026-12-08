# Fresh School End-to-End UI Test Pack

This folder contains separate Excel (`.xlsx`) sheets for **every bulk-importable entity**, plus copy-paste test values for all form-based UI steps so you can test a brand-new institution from **registration request -> SuperAdmin approval -> full campus operations** strictly through the UI (zero SQL inserts).

---

## Live URLs

- **College Portal (`CMS.Web`):** `https://var-habits-sponsorship-rug.trycloudflare.com` (Local: `https://localhost:7011`)
- **Platform SuperAdmin (`CMS.SuperAdmin`):** `https://bailey-disciplines-penetration-molecular.trycloudflare.com` (Local: `https://localhost:7021`)

---

## Step 1 — Submit New School Registration Request (`CMS.Web`)

Open `/Onboarding` (`Onboard Your College`) and submit:

| Field | Value |
|---|---|
| **College / Institution Name** | `Horizon Institute of Technology` |
| **Desired Subdomain Slug** | `horizon` |
| **College Code** | `HIT` |
| **Official Email** | `admin@horizon.edu.in` |
| **Contact Person** | `Dr. Rajesh Kulkarni` |
| **Contact Phone** | `9822011000` |
| **Campus Address** | `100 Innovation Park, Hinjewadi Phase 2, Pune 411057` |
| **Subscription Plan** | `University Suite (ENTERPRISE)` *(unlocks all modules including Library, Hostel & Transport)* |
| **Billing Cycle** | `Annual` |

---

## Step 2 — SuperAdmin Verification / Approval (`CMS.SuperAdmin`)

1. Sign in to `CMS.SuperAdmin` (`platform.admin`).
2. Open **Onboarding Queue** -> click **Horizon Institute of Technology (`HIT`)**.
3. Choose either flow:
   - **Option A (Full Stripe Payment Flow):** Click **Verify & Issue Stripe Payment Link**, copy or visit `/Onboarding/Track` on `CMS.Web` with College Name `Horizon Institute of Technology` & Code `HIT`, complete Stripe Checkout, and note the generated one-time Admin credentials.
   - **Option B (Instant Offline Approval Override):** Expand **Manual Offline Approval Override (Skip Stripe)**, leave `Admin Username = admin`, `Admin Email = admin@horizon.edu.in`, `Admin Temp Password = Temp@Cms2026`, and click **Manual Provision Without Stripe**.

> [!NOTE]
> Newly provisioned colleges automatically start with Active Academic Year **`2026-27`**, Default Grade Scheme **`CBCS-10PT`**, baseline **Fee Heads** (`TUITION`, `EXAM`), **Leave Types** (`CL`, `SL`), **Exam Types** (`Internal Assessment`, `End Semester Exam`), **Periods** (`1..`), and **Rooms** (`LH-101`, `LH-102`).

---

## Step 3 — Log In to the New School (`CMS.Web`)

1. Go to `/Account/Login` (on Cloudflare URL, enter College Code **`HIT`** or **`horizon`**).
2. Log in as **`admin`** with the temporary/provisioned password (change password on first login if prompted, e.g. `Horizon@2026`).

---

## Step 4 — Upload All Entity Excel Sheets in Dependency Order

Upload these `.xlsx` files strictly in order (`01` -> `11`):

| Order | File | Where to Upload in UI | Records Included |
|---|---|---|---|
| `01` | [01_academic_years.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/01_academic_years.xlsx) | **Admin -> Academic Masters -> Academic Years** | `2027-28`, `2028-29` (`IsActive=false` so `2026-27` stays active) |
| `02` | [02_grade_schemes.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/02_grade_schemes.xlsx) | **Admin -> Academic Masters -> Grade Schemes** | `NEP-10PT`, `ENG-ABS` (`CBCS-10PT` already default) |
| `03` | [03_departments.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/03_departments.xlsx) | **Admin -> Academic Masters -> Departments** | `CSE`, `ECE`, `MECH`, `MBA` |
| `04` | [04_programs.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/04_programs.xlsx) | **Admin -> Academic Masters -> Programs** | `BTECH-CSE` (8 sem), `BTECH-ECE` (8 sem), `BTECH-MECH` (8 sem), `MBA-GEN` (4 sem) |
| `05` | [05_courses.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/05_courses.xlsx) | **Admin -> Academic Masters -> Courses** | 8 subjects (`CS101`, `CS102`, `CS103L`, `CS201`, `EC101`, `EC102L`, `ME101`, `MB101`) |
| `06` | [06_sections.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/06_sections.xlsx) | **Admin -> Academic Masters -> Sections** | `BTECH-CSE` (Sem 1 Sec A & B, Sem 2 Sec A), `BTECH-ECE` Sem 1 A, `BTECH-MECH` Sem 1 A, `MBA-GEN` Sem 1 A |
| `07` | [07_batches.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/07_batches.xlsx) | **Admin -> Academic Masters -> Batches** | `2026-2030` (B.Tech programs) & `2026-2028` (`MBA-GEN`) |
| `08` | [08_teachers_faculty.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/08_teachers_faculty.xlsx) | **Academics -> Faculty & Staff -> Bulk Upload Faculty / Staff** | 6 teachers (`HOD-CSE`, `FAC-CSE-01`, `FAC-CSE-02`, `HOD-ECE`, `FAC-MECH-01`, `FAC-MBA-01`), password `Faculty@123`, portal logins auto-created (`hod.cse`, `fac.meera`, etc.) |
| `09` | [09_subject_allocations.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/09_subject_allocations.xlsx) | **Academics -> Faculty & Staff -> Bulk Upload Subject Allocations** | 8 faculty-course-section allocations under `2026-27` |
| `10` | [10_students.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/10_students.xlsx) | **Academics -> Students -> Bulk Upload Students** | 10 students across all 4 programs, auto-generated `EnrolmentNo`, portal logins (`Password: Student@123`) |
| `11` *(Opt.)* | [11_students_duplicate_error_test.xlsx](file:///d:/Anubhaw/Projects/CMS/test-data/fresh-school/11_students_duplicate_error_test.xlsx) | **Academics -> Students -> Bulk Upload Students** | Validation & duplicate test: adds `Dev Malhotra`, skips duplicate `Aarav Sharma` & invalid `UNKNOWN-PROG` with downloadable failed CSV |

---

## Step 5 — End-to-End Operational UI Test Data (Forms & Workflows)

After uploading `01`–`10`, use these inputs to test every remaining module in UI:

### A. Timetable & Attendance (`Academics -> Timetable` & `Attendance`)
- **Timetable Slot 1:** Section `BTECH-CSE — A` · Day `Monday` · Period `1 (09:00–09:50)` · Course `CS101` · Faculty `Meera Nair (FAC-CSE-01)` · Room `LH-101`
- **Timetable Slot 2:** Section `BTECH-CSE — A` · Day `Monday` · Period `2 (09:50–10:40)` · Course `CS102` · Faculty `Rajesh Kulkarni (HOD-CSE)` · Room `LH-101`
- **Clash Check Test:** Try scheduling `Meera Nair` at `Monday Period 1` for `BTECH-CSE — B` -> should reject with conflict!
- **Attendance:** Open **Academics -> Attendance** (logged in as `admin` or `fac.meera` with password `Faculty@123`), mark `Aarav Sharma`, `Diya Patel`, `Kabir Mehta` for `CS101`.

### B. Examinations & Semester Promotion (`Exam` & `Academics -> Promotions`)
- **Create Exam:** Name `Mid Term Sem 1 2026` · Type `Internal Assessment` · Academic Year `2026-27` · Program `BTECH-CSE` · Sem `1`
- **Marks Entry:** Enter marks for `CS101` (`Aarav Sharma`: `26/30`, `Diya Patel`: `28/30`, `Kabir Mehta`: `22/30`), lock & publish.
- **Semester Promotion (`Academics -> Promotions`):** Program `BTECH-CSE` · `Semester 1 -> 2` -> click **Preview Eligibility** -> select target Section `A (Sem 2)` -> click **Execute Promotion**.

### C. Fees & Counter Receipt (`Finance -> Fees`)
- **Fee Structure:** Year `2026-27` · Program `BTECH-CSE` · Sem `1` · `TUITION = ₹65,000`, `EXAM = ₹2,500` -> Save & Generate Demands.
- **Counter POS Collection:** Pick `Aarav Sharma` -> Collect `₹67,500` via `UPI` (`Ref: UPI-HIT-0001`) -> verify PDF/print Receipt.

### D. Campus Services (`Campus -> Library / Hostel / Transport`)
- **Library Book:** ISBN `978-0262046305` · Title `Introduction to Algorithms` · Author `Thomas H. Cormen` · Add Copy Barcode `HIT-LIB-001` -> Issue to `Aarav Sharma`.
- **Hostel:** Name `Boys Hostel A` (`Male`) · Room `A-101` (`Capacity: 2`, `MonthlyFee: 5000`) -> Allocate `Aarav Sharma`.
- **Transport:** Route `Route 1 - Hinjewadi` (`Fare: 2200`) · Stop `Wakad Chowk` -> Vehicle `MH-12-HIT-1001` (`Capacity: 40`) -> Allocate `Diya Patel`.

### E. Public Admissions (`Admission -> PublicApply` while logged out)
- **Applicant:** `Pranav Deshpande` · Email `pranav.deshpande@example.com` · Program `BTECH-CSE` · Quota `General` -> submit & track on `/Admission/PublicApply/Track`.

### F. Communication & Student Self-Service (`Communication` & `Portal`)
- **Notice:** Title `Welcome to Semester 1` · Body `Classes begin Monday 9:00 AM in LH-101.` -> Publish.
- **Student Login Check:** Open Incognito window -> log into `CMS.Web` using College Code `HIT`, `EnrolmentNo` of `Aarav Sharma` (shown in Students list / bulk import summary), password `Student@123` -> verify Attendance, Schedule, Fee Receipt, and Notices in Student Portal!
