(function () {
  "use strict";
  var C = window.CONNECT_SITE || {};
  var ua = navigator.userAgent || "";
  var isAndroid = /Android/i.test(ua);
  var isIOS = /iPhone|iPad|iPod/i.test(ua);
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };

  // links from config
  function setHref(sel, url) { var el = $(sel); if (el && url) el.href = url; }
  setHref("#dl-main", C.apk); setHref("#dl-arm", C.apkArm64); setHref("#dl-sum", C.checksums); setHref("#dl-rel", C.releases);
  $$("[data-release]").forEach(function (a) { if (C.releases) a.href = C.releases; });
  // on an Android phone every Download button downloads straight away; elsewhere they jump to the install guide
  if (isAndroid && C.apk) $$("[data-apk]").forEach(function (a) { a.href = C.apk; a.setAttribute("download", ""); });

  // device note
  var note = $("#device-note");
  if (note) {
    if (isIOS) note.textContent = "CONNECT is Android only for now. Open this page on an Android phone to download it.";
    else if (!isAndroid) note.textContent = "Open this page on your Android phone, or download the file here and send it to your phone.";
    else note.textContent = "Free for students. Tap the button, then open the file to install.";
  }

  // live release info (silently skipped if GitHub is unreachable or the repo is private)
  if (C.repo && window.fetch) {
    fetch("https://api.github.com/repos/" + C.repo + "/releases/latest", { headers: { Accept: "application/vnd.github+json" } })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (rel) {
        if (!rel || !rel.tag_name) return;
        var version = String(rel.tag_name).replace(/^v/i, "").split("-b")[0];
        var asset = (rel.assets || []).filter(function (a) { return a.name === "connect.apk"; })[0];
        var parts = ["Version " + version];
        if (asset && asset.size) parts.push(Math.round(asset.size / 1048576) + " MB");
        if (rel.published_at) parts.push("Updated " + new Date(rel.published_at).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" }));
        var meta = $("#release-meta");
        if (meta) meta.textContent = parts.join(" · ") + " · Free for students";
      })
      .catch(function () {});
  }

  // contact
  var contact = $("#contact");
  if (contact && C.contactEmail) { contact.href = "mailto:" + C.contactEmail; contact.hidden = false; }
  $$("[data-contact]").forEach(function (el) { el.textContent = C.contactEmail || "the contact details published on this website"; });

  // mobile menu
  var burger = $("#burger"), menu = $("#menu");
  if (burger && menu) {
    burger.addEventListener("click", function () {
      var open = menu.classList.toggle("open");
      burger.setAttribute("aria-expanded", open ? "true" : "false");
    });
    $$("a", menu).forEach(function (a) { a.addEventListener("click", function () { menu.classList.remove("open"); burger.setAttribute("aria-expanded", "false"); }); });
  }

  // scroll reveal
  var items = $$(".reveal");
  if ("IntersectionObserver" in window) {
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } });
    }, { threshold: 0.12 });
    items.forEach(function (el) { io.observe(el); });
  } else { items.forEach(function (el) { el.classList.add("in"); }); }

  var y = $("#year"); if (y) y.textContent = new Date().getFullYear();
})();
