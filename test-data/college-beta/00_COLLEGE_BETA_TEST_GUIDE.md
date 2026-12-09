# College Beta (BCN) — Multi-Tenancy End-to-End Test Pack

This test pack provisions **Beacon College of Management & Sciences** (`Slug: beacon`, `Code: BCN`) with completely separate departments, courses, faculty, students, books, hostels, mess food menus, and transport routes so you can verify strict tenant isolation side-by-side against **College Alpha (`APEX`)**.

---

## 1. Onboarding Registration (`/Onboarding` -> SuperAdmin Approval)
| Field | Value |
|---|---|
| **College Name** | `Beacon College of Management & Sciences` |
| **Desired Subdomain Slug** | `beacon` |
| **College Code** | `BCN` |
| **Official Email** | `admin@beacon-edu.org` |
| **Contact Person** | `Dr. Sanjay Chatterjee` |
| **Contact Phone** | `9900112200` |
| **Address** | `18 Residency Road, Richmond Town, Bengaluru 560025` |
| **Plan** | `University Suite (ENTERPRISE)` |
| **Billing Cycle** | `Annual` |

Approve in SuperAdmin, then log in on `CMS.Web` using College Code **`BCN`** (e.g., in an Incognito browser window while College Alpha stays open in your normal window!).

---

## 2. Scaled Bulk Excel Sheets (`.xlsx`) — Upload in Order (`01` -> `18`)
1. `01_academic_years.xlsx` -> **Admin -> Academic Masters -> Academic Years** (`4` future academic years `2027-28` to `2030-31`)
2. `02_grade_schemes.xlsx` -> **Admin -> Academic Masters -> Grade Schemes** (`4` schemes: `BCN-GPA10`, `BCN-HON`, `BCN-LAB`, `BCN-PG`)
3. `03_departments.xlsx` -> **Admin -> Academic Masters -> Departments** (`5` departments: `MGMT`, `COMM`, `BIOT`, `CSCI`, `HUM`)
4. `04_programs.xlsx` -> **Admin -> Academic Masters -> Programs** (`5` programs: 4 UG 6-sem degrees + 1 PG 4-sem MBA)
5. `05_courses.xlsx` -> **Admin -> Academic Masters -> Courses** (`66` subjects spanning every semester `1..6` / `1..4`)
6. `06_sections.xlsx` -> **Admin -> Academic Masters -> Sections** (`140` sections: `A..E` across all semesters of all 5 programs)
7. `07_batches.xlsx` -> **Admin -> Academic Masters -> Batches** (`14` intake cohorts matching 3-yr UG & 2-yr PG timelines)
8. `08_faculty_staff.xlsx` -> **Academics -> Faculty & Staff -> Staff Tab** (`25` staff: `20` teaching faculty (`HOD`/`FAC`) + `LIB`, `WRD`, `EXC`, `ACC`, `RG`; Password `Faculty@123`)
9. `09_subject_allocations.xlsx` -> **Academics -> Faculty & Staff -> Subject Allocations Tab** (`140` faculty-course-section allocations)
10. `10_students.xlsx` -> **Academics -> Students -> Bulk Import** (`400` students across all 5 programs, `A..E` sections, and active odd semesters; Password `Student@123`)
11. `11_library_books_and_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Bulk Upload Books & Shelf Copies** (`300` distinct book/journal titles + initial shelf copies)
12. `12_library_extra_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Add Multiple Copies** (`120` additional copies -> `420` total shelf copies)
13. `13_hostels.xlsx` -> **Campus -> Hostels -> Hostels Tab** (`6` hostels across Boys/Girls/PG CoEd)
14. `14_hostel_rooms_beds.xlsx` -> **Campus -> Hostels -> Rooms & Beds Tab** (`120` rooms / `~340` beds across blocks)
15. `15_hostel_mess_menus_foods.xlsx` -> **Campus -> Hostels -> Mess & Food Menu Tab** (`56` weekly menu items across Monday–Sunday × 4 meals)
16. `16_transport_routes.xlsx` -> **Campus -> Transport -> Routes Tab** (`12` Bengaluru campus routes)
17. `17_transport_stops.xlsx` -> **Campus -> Transport -> Stops Tab** (`48` ordered boarding stops)
18. `18_transport_vehicles.xlsx` -> **Campus -> Transport -> Fleet Vehicles Tab** (`18` buses assigned across routes)
19. `19_library_members.xlsx` -> **Campus -> Library -> Members Tab** (`425` members: `25` Staff/Faculty + `400` Students)

---

## 3. UI Form Data & Multi-Tenancy Isolation Checklist
- **Exam Cycle:** `Beacon Internal Sem 1 2026` · Program `BCA-AI` · Sem `1` · Year `2026-27` -> Add Schedule (`BCN-BCA101`, `Internal Assessment`, `MaxMarks: 30`) -> Enter Marks (`Zoya Khan: 27`, `Nikhil Bhat: 25`)
- **Fees:** Year `2026-27` · Program `BCA-AI` · Sem `1` -> `TUITION = 48000`, `EXAM = 1500` -> Generate Demands
- **Library / Hostel / Transport:** Log in as `bcn.librarian` / `bcn.warden` (`Faculty@123`):
  - Issue `BCN-BK-001` (Kotler Marketing Management) to `Rohan Nair`
  - Allocate `Tagore Residence Hall E-101` (`₹6000` room + `₹3200` South Indian Executive mess) to `Zoya Khan`
  - Allocate `Beacon North Line - Indiranagar` (`Domlur Flyover`, `₹2100`) to `Rohan Nair`
- **Multi-Tenancy Check:**
  1. Dashboard of `BCN` shows **12 Active Students, 10 Active Staff, 12 Admissions (`Direct Admitted`)** — zero counts leaked from `APEX` (`14` students)!
  2. Switching to **Library** in `BCN` shows only `BCN-BK-*` (8 titles / 12 copies) — none of `APX-BK-*`!
  3. Switching to **Hostels / Mess / Transport** in `BCN` shows only `Tagore Residence Hall`, `Sarojini Scholars Wing`, `KA-01-BCN-*` buses — none of `Aryabhatta Boys Hostel` or `MH-12-APX-*`!
  4. Reusing `01..18` in separate colleges with overlapping room codes (`A`) or year names (`2026-27`) works cleanly per-tenant with zero uniqueness collision!
