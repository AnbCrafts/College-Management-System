# College Alpha (APEX) — Multi-Tenancy End-to-End Test Pack

This test pack provisions **Apex Institute of Engineering & Technology** (`Slug: apex`, `Code: APEX`) completely through the UI so you can verify strict multi-tenant data isolation against **College Beta (`BCN`)**.

---

## 1. Onboarding Registration (`/Onboarding` -> SuperAdmin Approval)
| Field | Value |
|---|---|
| **College Name** | `Apex Institute of Engineering & Technology` |
| **Desired Subdomain Slug** | `apex` |
| **College Code** | `APEX` |
| **Official Email** | `admin@apex-tech.edu.in` |
| **Contact Person** | `Dr. Vikram Desai` |
| **Contact Phone** | `9811100100` |
| **Address** | `Plot 42, Hinjewadi Infotech Park, Pune 411057` |
| **Plan** | `University Suite (ENTERPRISE)` |
| **Billing Cycle** | `Annual` |

Approve in SuperAdmin (Stripe or Manual Offline Override with `admin` / `Temp@Cms2026`), then sign in on `CMS.Web` using College Code **`APEX`**.

---

## 2. Scaled Bulk Excel Sheets (`.xlsx`) — Upload in Order (`01` -> `18`)
1. `01_academic_years.xlsx` -> **Admin -> Academic Masters -> Academic Years** (`4` future academic years `2027-28` to `2030-31`)
2. `02_grade_schemes.xlsx` -> **Admin -> Academic Masters -> Grade Schemes** (`4` schemes: `APEX-10PT`, `APEX-LAB`, `APEX-HON`, `APEX-PG`)
3. `03_departments.xlsx` -> **Admin -> Academic Masters -> Departments** (`5` departments: `CSE`, `ECE`, `MECH`, `CIVIL`, `MBA`)
4. `04_programs.xlsx` -> **Admin -> Academic Masters -> Programs** (`5` programs: 4 UG 8-sem B.Tech + 1 PG 4-sem MBA)
5. `05_courses.xlsx` -> **Admin -> Academic Masters -> Courses** (`82` subjects spanning every semester `1..8` / `1..4`)
6. `06_sections.xlsx` -> **Admin -> Academic Masters -> Sections** (`180` sections: `A..E` across all semesters of all 5 programs)
7. `07_batches.xlsx` -> **Admin -> Academic Masters -> Batches** (`18` intake cohorts matching 4-yr UG & 2-yr PG timelines)
8. `08_faculty_staff.xlsx` -> **Academics -> Faculty & Staff -> Staff Tab** (`25` staff: `20` teaching faculty (`HOD`/`FAC`) + `LIB`, `WRD`, `EXC`, `ACC`, `RG`; Password `Faculty@123`)
9. `09_subject_allocations.xlsx` -> **Academics -> Faculty & Staff -> Subject Allocations Tab** (`140` faculty-course-section allocations)
10. `10_students.xlsx` -> **Academics -> Students -> Bulk Import** (`400` students across all 5 programs, `A..E` sections, and active odd semesters; Password `Student@123`)
11. `11_library_books_and_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Bulk Upload Books & Shelf Copies** (`300` distinct book/journal titles + initial shelf copies)
12. `12_library_extra_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Add Multiple Copies** (`120` additional copies -> `420` total shelf copies)
13. `13_hostels.xlsx` -> **Campus -> Hostels -> Hostels Tab** (`6` hostels across Boys/Girls/PG CoEd)
14. `14_hostel_rooms_beds.xlsx` -> **Campus -> Hostels -> Rooms & Beds Tab** (`120` rooms / `~340` beds across blocks)
15. `15_hostel_mess_menus_foods.xlsx` -> **Campus -> Hostels -> Mess & Food Menu Tab** (`56` weekly menu items across Monday–Sunday × 4 meals)
16. `16_transport_routes.xlsx` -> **Campus -> Transport -> Routes Tab** (`12` Pune campus routes)
17. `17_transport_stops.xlsx` -> **Campus -> Transport -> Stops Tab** (`48` ordered boarding stops)
18. `18_transport_vehicles.xlsx` -> **Campus -> Transport -> Fleet Vehicles Tab** (`18` buses assigned across routes)
19. `19_library_members.xlsx` -> **Campus -> Library -> Members Tab** (`425` members: `25` Staff/Faculty + `400` Students)

---

## 3. UI Form Data (Timetable, Attendance, Exams, Fees, Campus & Multi-Tenancy)
- **Timetable:** Section `BTECH-CSE — A` · Monday · Period 1 -> `APX-CS101` (`Meera Nair`), Period 2 -> `APX-CS102` (`Vikram Desai`)
- **Exam Cycle:** `Mid Term Sem 1 2026` · Program `BTECH-CSE` · Sem `1` · Year `2026-27` -> Add Schedule (`APX-CS101`, `Internal Assessment`, `MaxMarks: 30`) -> Enter Marks (`26, 28, 25, 24`) -> Lock -> Approve -> Process -> Publish
- **Fees:** Year `2026-27` · Program `BTECH-CSE` · Sem `1` -> `TUITION = 75000`, `EXAM = 2500` -> Generate Demands -> Collect Counter Receipt
- **Library Issue:** Log in as Librarian `apx.librarian` (`Faculty@123`), issue `APX-BK-001` to `Aarav Sharma`
- **Hostel & Transport Allocation:** Log in as Warden `apx.warden` (`Faculty@123`), allocate `Aryabhatta Boys Hostel A-101` (Mess `₹2800`) to `Aarav Sharma` and `Route A1 - Wakad Chowk` to `Diya Patel`
- **Multi-Tenancy Verification:** While logged into `APEX`, verify ZERO students, staff, books (`BCN-BK-*`), hostels (`Tagore Residence Hall`), buses (`KA-01-BCN-*`), or exams from **College Beta (`BCN`)** appear anywhere!
