// The theme picked with the header's button (or the dashboard's menu), applied before the first
// paint (src/layouts/Base.astro loads this file in <head>). A file, not inline code: the CSP.
try {
  var t = localStorage.getItem('site:theme');
  if (t === 'light' || t === 'dark') document.documentElement.dataset.theme = t;
} catch (e) {}
