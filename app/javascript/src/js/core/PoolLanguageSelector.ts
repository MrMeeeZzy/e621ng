document.addEventListener("change", event => {
  const select = event.target;
  if (!(select instanceof HTMLSelectElement) || !select.classList.contains("pool-language-select")) return;

  const destination = select.value;
  if (destination) window.location.assign(destination);
});
