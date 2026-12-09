# College Gamma (GAM) — Multi-Tenancy End-to-End Test Pack

This test pack provisions **Gamma Institute of Technology & Sciences** (`Slug: gamma`, `Code: GAM`) with completely separate departments, programs, courses, faculty, students, library books, hostels, mess food menus, and transport routes in the same volume as **College Alpha (`APEX`)** and **College Beta (`BCN`)**.

---

## 1. Onboarding Registration (`/Onboarding` -> SuperAdmin Approval)
| Field | Value |
|---|---|
| **College Name** | `Gamma Institute of Technology & Sciences` |
| **Desired Subdomain Slug** | `gamma` |
| **College Code** | `GAM` |
| **Official Email** | `admin@gamma-its.edu.in` |
| **Contact Person** | `Dr. Raghavendra Rao` |
| **Contact Phone** | `9848011220` |
| **Address** | `Campus Avenue, Madhapur HITEC City, Hyderabad 500081` |
| **Plan** | `University Suite (ENTERPRISE)` |
| **Billing Cycle** | `Annual` |

Admin login on `CMS.Web`: College Code **`GAM`**, Username **`admin`**, Password **`Temp@Cms2026`**.

---

## 2. Scaled Bulk Excel Sheets (`.xlsx`) — Upload in Order (`01` -> `19`)
1. `01_academic_years.xlsx` -> **Admin -> Academic Masters -> Academic Years** (`4` future academic years `2027-28` to `2030-31`)
2. `02_grade_schemes.xlsx` -> **Admin -> Academic Masters -> Grade Schemes** (`4` schemes: `GAM-10PT`, `GAM-LAB`, `GAM-HON`, `GAM-PG`)
3. `03_departments.xlsx` -> **Admin -> Academic Masters -> Departments** (`5` departments: `AIDS`, `IT`, `EEE`, `AERO`, `FIN`)
4. `04_programs.xlsx` -> **Admin -> Academic Masters -> Programs** (`5` programs: 4 UG 8-sem B.Tech + 1 PG 4-sem MBA)
5. `05_courses.xlsx` -> **Admin -> Academic Masters -> Courses** (`82` subjects spanning every semester `1..8` / `1..4`)
6. `06_sections.xlsx` -> **Admin -> Academic Masters -> Sections** (`180` sections: `A..E` across all semesters of all 5 programs)
7. `07_batches.xlsx` -> **Admin -> Academic Masters -> Batches** (`18` intake cohorts matching 4-yr UG & 2-yr PG timelines)
8. `08_faculty_staff.xlsx` -> **Academics -> Faculty & Staff -> Staff Tab** (`25` staff: `20` teaching faculty (`HOD`/`FAC`) + `LIB`, `WRD`, `EXC`, `ACC`, `RG`; Password `Faculty@123`)
9. `09_subject_allocations.xlsx` -> **Academics -> Faculty & Staff -> Subject Allocations Tab** (`140` faculty-course-section allocations)
10. `10_students.xlsx` -> **Academics -> Students -> Bulk Import** (`400` students across all 5 programs, `A..E` sections, and active odd semesters; Password `Student@123`)
11. `11_library_books_and_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Bulk Upload Books & Shelf Copies** (`300` distinct book/journal titles + `300` initial shelf copies)
12. `12_library_extra_copies.xlsx` -> **Campus -> Library -> OPAC Tab -> Add Multiple Copies** (`120` additional copies -> `420` total shelf copies)
13. `13_hostels.xlsx` -> **Campus -> Hostels -> Hostels Tab** (`6` hostels across Boys/Girls/PG CoEd)
14. `14_hostel_rooms_beds.xlsx` -> **Campus -> Hostels -> Rooms & Beds Tab** (`120` rooms / `336` beds across blocks)
15. `15_hostel_mess_menus_foods.xlsx` -> **Campus -> Hostels -> Mess & Food Menu Tab** (`56` weekly menu items across Monday–Sunday × 4 meals)
16. `16_transport_routes.xlsx` -> **Campus -> Transport -> Routes Tab** (`12` Hyderabad campus routes)
17. `17_transport_stops.xlsx` -> **Campus -> Transport -> Stops Tab** (`48` ordered boarding stops)
18. `18_transport_vehicles.xlsx` -> **Campus -> Transport -> Fleet Vehicles Tab** (`18` buses assigned across routes)
19. `19_library_members.xlsx` -> **Campus -> Library -> Members Tab** (`425` members: `25` Staff/Faculty + `400` Students)
