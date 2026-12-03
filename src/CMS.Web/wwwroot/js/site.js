document.addEventListener("DOMContentLoaded", () => {
  const sidebarToggle = document.getElementById("cms-sidebar-toggle");
  const sidebar = document.getElementById("cms-sidebar");
  if (sidebarToggle && sidebar) {
    sidebarToggle.addEventListener("click", () => {
      sidebar.classList.toggle("hidden");
    });
  }

  const themeToggle = document.getElementById("cms-theme-toggle");
  const root = document.documentElement;
  const savedTheme = localStorage.getItem("cms-theme");
  if (savedTheme === "dark") {
    root.setAttribute("data-theme", "dark");
  }
  if (themeToggle) {
    themeToggle.addEventListener("click", () => {
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      if (next === "dark") {
        root.setAttribute("data-theme", "dark");
      } else {
        root.removeAttribute("data-theme");
      }
      localStorage.setItem("cms-theme", next);
    });
  }

  document.querySelectorAll("[data-auto-dismiss]").forEach((el) => {
    const ms = parseInt(el.getAttribute("data-auto-dismiss") || "4000", 10);
    setTimeout(() => el.remove(), ms);
  });
});
