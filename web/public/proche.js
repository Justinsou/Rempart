// Page du proche : se connecter avec Google, puis accepter l'invitation ou répondre à une demande.
// La configuration vient de Firebase Hosting (/__/firebase/init.json) : aucune clé dans le dépôt.
import { initializeApp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js";
import { getAuth, GoogleAuthProvider, signInWithPopup, signInWithRedirect, getRedirectResult, onAuthStateChanged, signOut } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js";
import { getFirestore, doc, getDoc, updateDoc, serverTimestamp } from "https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js";

const config = await (await fetch("/__/firebase/init.json")).json();
// Même domaine que la page : la connexion marche aussi dans Safari, qui bloque les cookies tiers.
if (location.hostname.endsWith(".web.app") || location.hostname.endsWith(".firebaseapp.com")) config.authDomain = location.hostname;
const app = initializeApp(config);
export const auth = getAuth(app);
auth.languageCode = "fr";
export const db = getFirestore(app);
export { doc, getDoc, updateDoc, serverTimestamp };

/** L'identifiant à la fin de l'adresse : /i/<id> ou /r/<id>. */
export const idFromPath = () => decodeURIComponent(location.pathname.split("/").filter(Boolean).pop() || "");

export const $ = (id) => document.getElementById(id);
/** Affiche une étape. Le fond et Nimbus prennent l'humeur de l'étape, comme dans l'app. */
export function show(id, mood) {
  for (const s of document.querySelectorAll("section[data-step]")) s.hidden = s.id !== id;
  setMood(mood || document.getElementById(id)?.dataset.mood || "calm");
}
const couleurs = { calm: "#2B2670", pause: "#8A4708", waiting: "#0B5563", blocked: "#6E1F45", broken: "#3A3A44" };
export function setMood(mood) {
  document.body.dataset.mood = mood;
  const nimbus = document.querySelector("[data-nimbus]");
  if (nimbus) nimbus.src = `/nimbus/${mood}.svg`;
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", couleurs[mood]);
}
export function fail(message) {
  $("erreur-texte").textContent = message;
  show("erreur");
}

export async function signIn() {
  const provider = new GoogleAuthProvider();
  provider.setCustomParameters({ prompt: "select_account" });
  try { await signInWithPopup(auth, provider); }
  catch (e) {
    if (e.code === "auth/popup-blocked" || e.code === "auth/operation-not-supported-in-this-environment") await signInWithRedirect(auth, provider);
    else if (e.code !== "auth/popup-closed-by-user" && e.code !== "auth/cancelled-popup-request") throw e;
  }
}

export function onUser(callback) {
  getRedirectResult(auth).catch(() => {});
  onAuthStateChanged(auth, callback);
}

export async function changeAccount() { await signOut(auth); show("connexion"); }

export const prenom = (s) => (s || "").trim() || "Ton proche";
