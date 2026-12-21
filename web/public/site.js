// Accueil : le fond prend la couleur de l'étape au centre de l'écran, et les blocs apparaissent en défilant.
document.documentElement.classList.add("js");

const body = document.body;
const marque = document.querySelector("[data-humeur-nimbus]");
const couleurs = { calm: "#2B2670", pause: "#8A4708", waiting: "#0B5563", blocked: "#6E1F45", broken: "#3A3A44" };
const theme = document.querySelector('meta[name="theme-color"]');

function humeur(mood) {
  if (body.dataset.mood === mood) return;
  body.dataset.mood = mood;
  if (marque) marque.src = `/nimbus/${mood}.svg`;
  theme?.setAttribute("content", couleurs[mood]);
}

// La section qui traverse le milieu de l'écran décide de la couleur.
const milieu = new IntersectionObserver((entries) => {
  for (const e of entries) if (e.isIntersecting) humeur(e.target.dataset.mood);
}, { rootMargin: "-50% 0px -50% 0px" });
document.querySelectorAll("main [data-mood]").forEach((s) => milieu.observe(s));

// Une fois vu, un bloc reste affiché.
const apparition = new IntersectionObserver((entries) => {
  for (const e of entries) if (e.isIntersecting) { e.target.classList.add("visible"); apparition.unobserve(e.target); }
}, { threshold: 0.2 });
document.querySelectorAll(".etape, .proches, .grille").forEach((s) => apparition.observe(s));
