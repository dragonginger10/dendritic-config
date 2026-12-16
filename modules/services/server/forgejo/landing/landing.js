// Fills "From the shelves" with the most recently updated public repos, through
// Forgejo's own API. Text goes in with textContent, never as HTML.
(() => {
  const grid = document.getElementById("dl-repos");
  if (!grid) return;

  const el = (tag, cls, text) => {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text) n.textContent = text;
    return n;
  };

  fetch(grid.dataset.api, { headers: { Accept: "application/json" } })
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then(({ data }) => {
      const repos = (data || []).filter((r) => !r.private && !r.fork);
      if (repos.length === 0) {
        grid.replaceChildren(el("p", "dl-muted dl-empty", "The shelves are empty for now."));
        return;
      }
      grid.replaceChildren(
        ...repos.map((r) => {
          const card = el("a", "dl-card");
          card.href = r.html_url;
          card.append(
            el("strong", "dl-card-title", r.name),
            el("span", "dl-card-desc", r.description || "No description yet."),
            el("span", "dl-card-lang", r.language || ""),
          );
          return card;
        }),
      );
    })
    .catch(() => {}); // keep the "browse them all" fallback
})();
