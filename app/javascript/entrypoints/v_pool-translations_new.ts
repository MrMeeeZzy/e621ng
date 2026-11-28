import "./v_pool-translations_manage";
import State from "@/utility/StateUtils";

State.onReady(() => {
  const search = document.querySelector<HTMLInputElement>("#pool_translation_language_search");
  const select = document.querySelector<HTMLSelectElement>("#pool_translation_language");
  const status = document.querySelector<HTMLElement>("#pool-language-search-status");
  const suggestions = document.querySelector<HTMLUListElement>("#pool-language-suggestions");
  if (!search || !select || !status || !suggestions) return;

  const placeholder = select.querySelector<HTMLOptionElement>('option[value=""]');
  const languages = Array.from(select.options).filter(option => option.value !== "");
  if (!placeholder) return;

  const normalize = (value: string): string => value.normalize("NFKD").replace(/\p{M}/gu, "").toLocaleLowerCase("en");
  let matches: HTMLOptionElement[] = [];
  let activeIndex = -1;

  const closeSuggestions = (): void => {
    suggestions.hidden = true;
    search.setAttribute("aria-expanded", "false");
    search.removeAttribute("aria-activedescendant");
    activeIndex = -1;
  };

  const setActive = (index: number): void => {
    const items = Array.from(suggestions.querySelectorAll<HTMLLIElement>("li[data-code]"));
    if (items.length === 0) return;
    activeIndex = (index + items.length) % items.length;
    items.forEach((item, itemIndex) => item.setAttribute("aria-selected", String(itemIndex === activeIndex)));
    search.setAttribute("aria-activedescendant", items[activeIndex].id);
  };

  const choose = (code: string): void => {
    const language = languages.find(option => option.value === code);
    if (!language) return;
    select.value = code;
    select.dispatchEvent(new Event("change", { bubbles: true }));
    search.value = language.textContent ?? "";
    status.textContent = `${search.value} selected`;
    closeSuggestions();
  };

  search.addEventListener("input", () => {
    const query = normalize(search.value.trim());
    const selected = select.value;
    matches = query.length < 2 ? languages : languages.filter(option => normalize(option.textContent ?? "").includes(query));
    const options: HTMLOptionElement[] = [placeholder, ...matches];
    if (matches.length === 0) {
      const empty = new Option("No matching languages", "", false, false);
      empty.disabled = true;
      options.push(empty);
    }
    select.replaceChildren(...options);
    select.value = matches.some(option => option.value === selected) ? selected : "";
    if (query.length < 2) {
      status.textContent = "Type at least 2 letters to see suggestions";
      closeSuggestions();
      return;
    }

    status.textContent = `${matches.length} language${matches.length === 1 ? "" : "s"} found`;
    suggestions.replaceChildren();
    if (matches.length === 0) {
      const empty = document.createElement("li");
      empty.textContent = "No matching languages";
      empty.setAttribute("aria-disabled", "true");
      suggestions.append(empty);
    } else {
      matches.slice(0, 8).forEach(option => {
        const item = document.createElement("li");
        item.id = `pool-language-suggestion-${option.value}`;
        item.dataset.code = option.value;
        item.setAttribute("role", "option");
        item.setAttribute("aria-selected", "false");
        item.textContent = option.textContent;
        suggestions.append(item);
      });
    }
    suggestions.hidden = false;
    search.setAttribute("aria-expanded", "true");
    activeIndex = -1;
    search.removeAttribute("aria-activedescendant");
  });

  search.addEventListener("keydown", event => {
    if (event.key === "Escape") {
      closeSuggestions();
    } else if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      if (suggestions.hidden) select.focus();
      else setActive(activeIndex + (event.key === "ArrowDown" ? 1 : -1));
    } else if (event.key === "Enter" && !suggestions.hidden && matches.length > 0) {
      event.preventDefault();
      choose(matches[activeIndex < 0 ? 0 : activeIndex].value);
    }
  });

  suggestions.addEventListener("click", event => {
    const target = event.target;
    if (!(target instanceof HTMLElement)) return;
    const item = target.closest<HTMLLIElement>("li[data-code]");
    if (item?.dataset.code) choose(item.dataset.code);
  });

  document.addEventListener("click", event => {
    if (!(event.target instanceof Node) || !search.parentElement?.contains(event.target)) closeSuggestions();
  });
  select.addEventListener("focus", closeSuggestions);
});
